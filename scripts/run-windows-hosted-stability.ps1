#Requires -Version 5.1

<#
    Hosted-only Windows verification for fleet item group 4.

    This entry point deliberately excludes U6 and the live tests/e2e-windows
    fixture run: both acquire the real desktop lease, and the repository's
    README says that tier cannot run on a hosted runner. The Start Menu library
    test is a smaller, explicit live-surface check and is only accepted when it
    produces ten observable round trips. A skip is not a pass.

    CPU pressure is one non-allocating, below-normal worker pinned to one
    logical CPU. Each child command is launched through the existing job-object
    bounded-process helper, so the pressure and the command have a finite
    lifetime and no runner artifacts leave RUNNER_TEMP.
#>
[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$RepeatLibrary
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:RepoRoot = Split-Path -Parent $PSScriptRoot
$script:StartMenuTest = 'system::shell::shell_surface_open::command_live_tests::opening_the_start_menu_round_trips_into_the_snapshot'
$script:LogPath = $null
$script:CargoPath = $null
$script:PowerShellPath = $null

function Write-RunLog {
    param([Parameter(Mandatory = $true)][string]$Message)
    $line = '{0} {1}' -f ([DateTime]::UtcNow.ToString('o')), $Message
    if ($script:LogPath) { Add-Content -LiteralPath $script:LogPath -Value $line }
    Write-Host $line
}

function Get-OutputTail {
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return '<no child output>' }
    $lines = @($Text -split '\r?\n' | Where-Object { $_ -ne '' })
    return (($lines | Select-Object -Last 24) -join [Environment]::NewLine)
}

function Assert-DisposableHostedRunner {
    if ($env:GITHUB_ACTIONS -ne 'true' -or
        $env:RUNNER_OS -ne 'Windows' -or
        $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or
        [string]::IsNullOrWhiteSpace($env:RUNNER_TEMP)) {
        throw 'hosted stability smoke refuses: expected a GitHub-hosted Windows runner with RUNNER_TEMP'
    }
    if (-not [string]::IsNullOrWhiteSpace($env:AGENT_DESKTOP_NATIVE_E2E_RUNNER)) {
        throw 'hosted stability smoke refuses: AGENT_DESKTOP_NATIVE_E2E_RUNNER must be unset; live U6/E2E is out of scope'
    }
    $existing = @(Get-Process -Name 'agent-desktop', 'AgentDeskFixture' -ErrorAction SilentlyContinue)
    if ($existing.Count -gt 0) {
        $ids = $existing | ForEach-Object { $_.Id }
        throw "hosted stability smoke refuses a contaminated runner: existing product/fixture PID(s) $($ids -join ', ')"
    }
}

function Invoke-BoundedChecked {
    param(
        [Parameter(Mandatory = $true)][string]$Label,
        [Parameter(Mandatory = $true)][string]$FilePath,
        [string[]]$ArgumentList = @(),
        [Parameter(Mandatory = $true)][int]$TimeoutSeconds,
        [int]$ExpectedExitCode = 0,
        [switch]$AllowFailure
    )
    $command = ((@($FilePath) + $ArgumentList) -join ' ')
    Write-RunLog "BEGIN label=$Label timeout_seconds=$TimeoutSeconds expected_exit=$ExpectedExitCode command=$command"
    $result = Invoke-BoundedProcess `
        -FilePath $FilePath `
        -ArgumentList $ArgumentList `
        -WorkingDirectory $script:RepoRoot `
        -TimeoutSeconds $TimeoutSeconds `
        -MaxCaptureBytes 20971520
    $combined = "{0}`n{1}" -f $result.StdOut, $result.StdErr
    $bad = $result.TimedOut -or $result.OutputLimited -or $result.ExitCode -ne $ExpectedExitCode
    Write-RunLog "END label=$Label exit_code=$($result.ExitCode) timed_out=$($result.TimedOut) output_limited=$($result.OutputLimited) wall_ms=$([int]$result.WallMs) cpu_ms=$($result.CpuMs)"
    if ($result.TerminationNote) { Write-RunLog "NOTE label=$Label termination=$($result.TerminationNote)" }
    if ($bad) {
        Write-RunLog "TAIL label=$Label`n$(Get-OutputTail -Text $combined)"
        if (-not $AllowFailure) {
            throw "${Label}: bounded child did not meet its expected result"
        }
    }
    return [pscustomobject]@{ Result = $result; Text = $combined; Command = $command }
}

function Start-CpuPressure {
    $workerPath = Join-Path ([IO.Path]::GetTempPath()) ('agent-desktop-cpu-pressure-' + [guid]::NewGuid().ToString('N') + '.ps1')
    $workerCode = 'while ($true) { [void][System.Threading.Thread]::SpinWait(100000) }'
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($workerPath, $workerCode, $utf8)
    try {
        $handle = Start-BoundedProcess `
            -FilePath $script:PowerShellPath `
            -ArgumentList @('-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-File', $workerPath) `
            -WorkingDirectory $script:RepoRoot
        try {
            $worker = Get-Process -Id $handle.ProcessId -ErrorAction Stop
            $worker.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal
            $worker.ProcessorAffinity = [IntPtr]1
            Write-RunLog "CPU_PRESSURE start pid=$($handle.ProcessId) priority=BelowNormal affinity=0x1 worker=$workerPath"
            return [pscustomobject]@{ Handle = $handle; Worker = $worker; WorkerPath = $workerPath; ProcessId = $handle.ProcessId }
        } catch {
            Stop-BoundedProcess -Handle $handle
            throw "CPU pressure worker could not be constrained to one below-normal core: $($_.Exception.Message)"
        }
    } catch {
        Remove-Item -LiteralPath $workerPath -Force -ErrorAction SilentlyContinue
        throw
    }
}

function Stop-CpuPressure {
    param($Pressure)
    if ($null -eq $Pressure) { return }
    try {
        Stop-BoundedProcess -Handle $Pressure.Handle
        if (-not $Pressure.Worker.WaitForExit(5000)) {
            throw 'CPU pressure worker did not stop with the bounded job'
        }
        Write-RunLog "CPU_PRESSURE stop pid=$($Pressure.ProcessId)"
    } finally {
        $Pressure.Worker.Dispose()
        Remove-Item -LiteralPath $Pressure.WorkerPath -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-UnderCpuPressure {
    param(
        [Parameter(Mandatory = $true)][string]$Label,
        [Parameter(Mandatory = $true)][string]$FilePath,
        [string[]]$ArgumentList = @(),
        [Parameter(Mandatory = $true)][int]$TimeoutSeconds,
        [int]$ExpectedExitCode = 0
    )
    $pressure = $null
    try {
        $pressure = Start-CpuPressure
        $outcome = Invoke-BoundedChecked `
            -Label $Label `
            -FilePath $FilePath `
            -ArgumentList $ArgumentList `
            -TimeoutSeconds $TimeoutSeconds `
            -ExpectedExitCode $ExpectedExitCode
        if ($FilePath -eq $script:CargoPath -and
            $outcome.Text -notmatch 'test result:\s+ok\.\s+[1-9]\d* passed;\s+0 failed') {
            throw "$Label did not report any passing tests"
        }
        if ($ExpectedExitCode -eq 1 -and $outcome.Text -notmatch 'seeded-failure|SelfTestSeedFailure') {
            throw "$Label did not exercise the seeded failure"
        }
    } finally {
        Stop-CpuPressure -Pressure $pressure
    }
}

function Invoke-StartMenuAttempts {
    $passed = 0
    $failed = 0
    $notMeasured = $false
    for ($attempt = 1; $attempt -le 10; $attempt++) {
        $label = "start-menu-attempt-$attempt-of-10"
        $run = Invoke-BoundedChecked `
            -Label $label `
            -FilePath $script:CargoPath `
            -ArgumentList @('test', '--locked', '-p', 'agent-desktop-windows', '--lib', $script:StartMenuTest, '--', '--exact', '--nocapture', '--test-threads=1') `
            -TimeoutSeconds 75 `
            -AllowFailure
        $skipped = $run.Text -match '(?im)skip start-menu round trip'
        $successful = $run.Result.ExitCode -eq 0 -and -not $run.Result.TimedOut -and -not $run.Result.OutputLimited -and
            $run.Text -match '(?im)test result:\s+ok\.\s+1 passed;\s+0 failed'
        if ($skipped) {
            $notMeasured = $true
            Write-RunLog "START_MENU_NOT_MEASURED attempt=$attempt reason=hosted shell declined Start Menu; no pass inferred"
            break
        }
        if ($successful) {
            $passed++
            Write-RunLog "START_MENU_PASS attempt=$attempt passed=$passed failed=$failed"
        } else {
            $failed++
            Write-RunLog "START_MENU_FAIL attempt=$attempt passed=$passed failed=$failed"
            Write-RunLog "START_MENU_FAIL_TAIL attempt=$attempt`n$(Get-OutputTail -Text $run.Text)"
        }
    }
    if ($notMeasured) {
        throw 'Start Menu validation was not measured: the hosted shell declined the surface; owner-machine E2E remains required'
    }
    if ($passed -ne 10 -or $failed -ne 0) {
        throw "Start Menu validation failed: passed=$passed failed=$failed required=10 measurable passes"
    }
    Write-RunLog 'START_MENU_SUMMARY attempts=10 passed=10 failed=0 skipped=0'
}

function Invoke-LibraryRepeats {
    # Use the platform's default parallelism without a filter or background load.
    for ($round = 1; $round -le 3; $round++) {
        $run = Invoke-BoundedChecked `
            -Label "quiet-library-$round-of-3" `
            -FilePath $script:CargoPath `
            -ArgumentList @('test', '--locked', '-p', 'agent-desktop-windows', '--lib') `
            -TimeoutSeconds 240
        $summary = [regex]::Match($run.Text, 'test result:\s+ok\.\s+([1-9]\d*) passed;\s+0 failed;\s+(\d+) ignored;\s+\d+ measured;\s+0 filtered out')
        if (-not $summary.Success) {
            throw "Round $round did not report an unfiltered Windows library result"
        }
        Write-RunLog "QUIET_LIBRARY round=$round passed=$($summary.Groups[1].Value) ignored=$($summary.Groups[2].Value)"
    }
    $pressure = $null
    try {
        $pressure = Start-CpuPressure
        Invoke-StartMenuAttempts
        if ($pressure.Worker.HasExited -or $pressure.Worker.TotalProcessorTime.TotalMilliseconds -le 0) {
            throw 'Background load was not measured through the end of the Start Menu attempts'
        }
        Write-RunLog "START_MENU_LOAD cpu_ms=$($pressure.Worker.TotalProcessorTime.TotalMilliseconds)"
    } finally {
        Stop-CpuPressure -Pressure $pressure
    }
}

if ($DryRun) {
    Write-Host 'DRY_RUN: no desktop, process, cargo, or CPU-pressure action will run.'
    Write-Host "DRY_RUN: Start Menu test x10 = cargo test --locked -p agent-desktop-windows --lib $script:StartMenuTest -- --exact --nocapture --test-threads=1"
    if ($RepeatLibrary) {
        Write-Host 'DRY_RUN: three quiet, parallel, unfiltered Windows library passes, then Start Menu attempts under background load'
        exit 0
    }
    Write-Host 'DRY_RUN: library pressure groups = system::launch:: and system::cursor_overlay::render'
    Write-Host 'DRY_RUN: hosted E2E self-tests = contract self-test and seeded-failure exit contract'
    exit 0
}

try {
    Assert-DisposableHostedRunner
    $logPath = Join-Path $env:RUNNER_TEMP ('agent-desktop-hosted-stability-' + [guid]::NewGuid().ToString('N') + '.log')
    $script:LogPath = $logPath
    Set-Content -LiteralPath $script:LogPath -Value ('started_utc=' + [DateTime]::UtcNow.ToString('o'))
    Write-RunLog "INPUT runner_os=$env:RUNNER_OS runner_environment=$env:RUNNER_ENVIRONMENT runner_temp=$env:RUNNER_TEMP home=$env:HOME userprofile=$env:USERPROFILE repo=$script:RepoRoot"
    Write-RunLog 'INPUT scope=hosted-only; no U6, no live Run-E2E fixture, no artifact upload, no screenshot or clipboard capture'

    Import-Module (Join-Path $script:RepoRoot 'tests\e2e-windows\BoundedProcess.psm1') -Force

    $script:CargoPath = (Get-Command cargo.exe -ErrorAction Stop).Source
    $script:PowerShellPath = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (-not (Test-Path -LiteralPath $script:PowerShellPath -PathType Leaf)) { throw "Windows PowerShell not found at $script:PowerShellPath" }
    Write-RunLog "INPUT cargo=$script:CargoPath powershell=$script:PowerShellPath"

    Invoke-BoundedChecked `
        -Label 'compile Windows library test binary' `
        -FilePath $script:CargoPath `
        -ArgumentList @('test', '--locked', '-p', 'agent-desktop-windows', '--lib', '--no-run') `
        -TimeoutSeconds 480 | Out-Null


    if ($RepeatLibrary) {
        Invoke-LibraryRepeats
        Write-RunLog 'FINAL status=PASS quiet_rounds=3 loaded_start_menu=10'
        exit 0
    }

    Invoke-UnderCpuPressure `
        -Label 'library pressure launch group' `
        -FilePath $script:CargoPath `
        -ArgumentList @('test', '--locked', '-p', 'agent-desktop-windows', '--lib', 'system::launch::', '--', '--test-threads=1') `
        -TimeoutSeconds 240 | Out-Null

    Invoke-UnderCpuPressure `
        -Label 'library pressure cursor overlay render group' `
        -FilePath $script:CargoPath `
        -ArgumentList @('test', '--locked', '-p', 'agent-desktop-windows', '--lib', 'system::cursor_overlay::render', '--', '--test-threads=1') `
        -TimeoutSeconds 180 | Out-Null

    $powershellArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File')
    Invoke-UnderCpuPressure `
        -Label 'E2E contract gate self-test under pressure' `
        -FilePath $script:PowerShellPath `
        -ArgumentList ($powershellArgs + (Join-Path $script:RepoRoot 'scripts\check-e2e-windows-contract.ps1') + @('-SelfTest')) `
        -TimeoutSeconds 90 | Out-Null

    Invoke-UnderCpuPressure `
        -Label 'E2E seeded-failure exit contract under pressure' `
        -FilePath $script:PowerShellPath `
        -ArgumentList ($powershellArgs + (Join-Path $script:RepoRoot 'tests\e2e-windows\Run-E2E.ps1') + @('-SelfTestSeedFailure')) `
        -TimeoutSeconds 60 `
        -ExpectedExitCode 1 | Out-Null

    Invoke-StartMenuAttempts
    Write-RunLog "FINAL status=PASS log=$script:LogPath"
    Write-Host "PASS: hosted stability smoke completed; brief log kept at $script:LogPath"
    exit 0
} catch {
    $message = $_.Exception.Message -replace '[\r\n]+', ' '
    if ($script:LogPath) { Write-RunLog "FINAL status=FAIL reason=$message log=$script:LogPath" }
    Write-Error "Windows hosted stability smoke failed: $message`nLog: $script:LogPath"
    exit 1
}
