# 路線圖

> 本 repo 後續工作的單一真相源。做完一項，就在同一個 commit 刪掉那一列；新工作只加在這裡。
> 現況段的數字是 2026-11-02 依 `main` `296ef839` 查的快照，開工前先重查（指令見各列「證據」）。

## 現況
`vercel-labs/agent-desktop`（Rust，OS 無障礙樹桌面操控 CLI 與 C 函式庫）的個人 fork，維護重心是 Windows 11 原生（UI Automation）。2026-11-02 查：本 fork 是 `upstream/main` `9eb9b296`（`Video remove (#421)`）加 8 個 fork 自己的 commit（`296ef839` 時），`git rev-list --left-right --count HEAD...upstream/main` 回 `8 0`，所以 commit 軸沒有待審項目，與 `FORK.md` 第 1 節「完整追蹤 `upstream/main`」一致。上游水位在 `tools/upstream_baseline.json`：`track: release` 加 `ticket_cutoff: release`，2026-11-02 的水位是 release `v1.0.2`（`a47ed664`）、PR #476、issue #465；2026-11-10 已移到 `v1.2.0`（`2b0a7334`）、PR #569、issue #577，見下方該日段落與 ADR-009。2026-11-02 `python tools/check_upstream_updates.py` exit 0，PR、issue、monitored 皆無待審。上游 PR 381 筆（`gh pr list -R vercel-labs/agent-desktop --state all --limit 1000`：已合併 239、關閉未合併 81、開著 61）、issue 81 筆（`gh issue list ... --state all`：開著 41、已關 40），142 筆未合併 PR 已逐筆和本 fork 差異檔比對，結論在 `docs/fork/DECISIONS.md` ADR-007。注意上游把堆疊 PR 合進非 `main` 的分支（#445、#447 合進 `laf/identity-linux-windows`），所以「已合併」不等於已在本 fork。`main` 最近一次 push（`a67bf683`）的 CI、CodeQL、Fork Maintenance、Supply Chain 皆 success；code scanning 3 筆告警全為 fixed、Dependabot 告警 4 筆 open（`apps/docs/pnpm-lock.yaml`：medium 2、low 2；2026-11-03 已駁回，見下方該日段落）、分支保護未設（`gh api repos/SanHsien/agent-desktop/branches/main/protection` 回 404）、fork 的 issue 功能關閉、已有 GitHub release `fork-v1.0.2`（`gh release list -R SanHsien/agent-desktop`）。Windows 本機閘門 2026-11-02：`cargo fmt`、`clippy -D warnings`、binary 與 FFI 測試綠；`agent-desktop-windows --lib` 在維護者本機 8 筆失敗，其中 5 筆單獨重跑通過（負載造成的逾時），另外 3 筆見近期表。

2026-11-03 依 `c4fcaf5c0f9f42a21bf6b459bdcbf47955631c83` 查核：產品差異仍為 32 檔，逐檔理由與移除條件見 `docs/DIVERGENCE.md`，本機門禁會核對工作樹清單。Dependabot alerts #1 至 #4 仍為 open。四個更新 job 的錯誤皆為 `security_update_not_possible`：esbuild 可解析 0.27.7、修補起點 0.28.1（[run 41382315526](https://github.com/SanHsien/agent-desktop/actions/runs/41382315526)）；katex 可解析 0.16.47、修補起點 0.18.2（[run 41384301617](https://github.com/SanHsien/agent-desktop/actions/runs/41384301617)）；minimatch 可解析 10.2.6、修補起點 11.0.1（[run 41384299084](https://github.com/SanHsien/agent-desktop/actions/runs/41384299084)）；glob 可解析 11.1.0、修補起點 14.0.2（[run 41384298858](https://github.com/SanHsien/agent-desktop/actions/runs/41384298858)）。這些是 2026-11-02 的失敗 run；可解析版本上限低於修補起點，更新無法產生安全版本。

2026-11-03 依 `846d047f7894de8b575fc9ba65dd1c232b460271` 的碼頁診斷：具名 lease 測試以非 ASCII 合成值在碼頁 950 重現 UTF-8 解碼失敗，測試改為 cmd `/U` 與嚴格 UTF-16LE 解碼後，在碼頁 950、65001 各通過 1 筆；產品差異清單增為 33 檔。其餘 7 筆的名稱與原失敗輸出未收錄於 repo，8 筆調查仍未完成，詳見 [Windows lib 診斷](docs/fork/WINDOWS-LIB-TESTS.md)。GitHub Actions 已停用（維護者提供的狀態），此 SHA 的 CI 驗證不可用；既有成功 run 的歷史快照仍保留。本機 `dev_check.ps1 -Full` 通過 46 筆衛生測試及 33 檔差異清單核對，npm native binary 不存在而略過狀態檢查；格式、Windows host Clippy 與 launch 群組 24 筆測試通過。額外的架構門禁 exit 1：G11 自測未偵測植入違規；以此 SHA 未修改的檢查器單獨執行隔離 fixture 自測亦重現相同失敗。

2026-11-03 依 `a1f4ee3224be540736ce82ef6df045b8c9ae997e` 查核：GitHub Actions 已恢復，手動觸發的 CI（[run 41621479058](https://github.com/SanHsien/agent-desktop/actions/runs/41621479058)）全部 job 成功，含 `Test (Windows)`、`Test (Windows ARM64)`、`Windows lib-test parity (x64 vs ARM64)`、`Format`、`Rust 1.89 MSRV`，涵蓋 `846d047f` 與 lease 測試修正 `85a1e5a2`。`apps/docs/pnpm-lock.yaml` 的 Dependabot alerts #1 至 #4 已以 `tolerable_risk` 駁回並附理由（上游的文件站、本 fork 不建置不部署，升級會與上游同步衝突；見 `docs/fork/DECISIONS.md` ADR-006 第 5 點），`gh api 'repos/SanHsien/agent-desktop/dependabot/alerts?state=open'` 為 0 筆。

2026-11-07 查核：進行 Windows lib 測試失敗重現觀察與分類，詳見 [Windows lib 診斷](docs/fork/WINDOWS-LIB-TESTS.md)。8 筆中：1 筆為測試缺陷（`a_launched_process_never_inherits_the_lease_handoff_key`，碼頁 950 UTF-8 假設，既有 commit `85a1e5a2` 已修復）；2 筆成因未證實（懷疑與環境變數/私有 DACL 相關）；4 筆為全量並行負載逾時（單獨重跑回報耗時 0.92s~9.62s 通過）；1 筆為 Windows 11 真實桌面 Start Menu 動畫與失焦 cloaking 競爭。透過 `scripts/cargo-test-isolated-home.sh` 執行，碼頁 950 下全套 1542 筆 exit 0；碼頁 65001 下 exit 101（1541 passed, 1 failed，單一失敗為 StartMenu 抖動，單獨重跑 27.77s 通過）。本次未觀察到語系相關產品缺陷。原近期工作拆為具體後續列收斂。

2026-11-10 查核：`Upstream check` 2026-11-09 failure（上游 2026-11-04 發 `v1.2.0`）。已把 `2b0a7334` 以 `git merge --no-ff` 併入，水位推到 `v1.2.0`、PR #569、issue #577，逐項結論見 `docs/fork/DECISIONS.md` ADR-009。合併後 `python tools/check_divergence.py` 仍是 34 檔且 Base 改為 `2b0a7334`；乾淨 `c34b8b9f` 的 `agent-desktop-windows --lib` 為 1543 passed／0 failed，合併後為 1482 passed／0 failed（#442 刪除 Windows 的 Chrome 修復與路徑回退解析及其 61 個測試名）。`python tools/check_upstream_updates.py --strict` exit 0。

2026-11-21 查核：`Supply Chain` 自 2026-11-18 起因 `RUSTSEC-2026-0543`（chrono 無人維護）失敗，chrono 只經 `uiautomation 0.25.0` 進入 Windows 後端。`Cargo.lock` 的 `uiautomation` 升到 0.25.3（2026-11-20 的 0.25.2 起不再依賴 chrono），連帶 `uiautomation_derive` 0.7.11、`syn` 3.0.10、`proc-macro2` 1.0.107、`quote` 1.0.47；`Cargo.toml` 沒動，`deny.toml` 沒加例外，本機 `cargo deny --locked check advisories licenses bans sources` 通過。依賴新鮮度：`codeql-action` 重釘 v4.39.4、`rustix` 的 deferral 刪除、`zbus` 的 deferral 更新到 6.5.0，`python tools/check_dependency_freshness.py --strict` exit 0。依據與驗證見 `docs/fork/DECISIONS.md` ADR-013。

2026-12-25 查核：已把上游 `v1.4.1` 併入，產品差異 64 檔；取捨與補上的 MCP 限制見 `docs/fork/DECISIONS.md` ADR-018。

2027-01-01，文件站修補 Dependabot #20、#21 與本機稽核發現的 `js-yaml`。Windows 的文件搜尋、型別檢查與靜態建置通過，兩項低風險依賴保留 ADR-016 的處置。詳見[文件站覆核](docs/fork/DECISIONS.md)。

## 近期：可以直接動手

2026-12-30 開始功能表在背景負載下 10 次皆通過，兩組時限測試及三輪完整程式庫測試也已通過，詳見 [Windows 測試紀錄](docs/fork/WINDOWS-LIB-TESTS.md)。維護者機器的 U6 仍需獨立測試畫面與新的操作時段。

2026-12-30 維護者決定那一輪略過 Linux 專用依賴；2027-01-01 維護者同意保留 `zbus` 5.19.3 與 `zvariant` 5.15.2 的升級，共用稽核已通過，詳見 [ADR-020](docs/fork/DECISIONS.md)。

| 項目 | 為什麼 | 驗收方式 | 建議執行者 | 證據 |
| --- | --- | --- | --- | --- |
| 4.3 在維護者本機真機跑一次 Windows live E2E 並留下結果 | **暫緩。** 前次授權已結束，待確認隔離桌面及新的操作授權後再執行。避開私人視窗，結束後還原剪貼簿。hosted smoke 只驗 library surface 與無桌面 harness self-tests，**不能替代**完整 U6／fixture live E2E；`tests/e2e-windows/README.md` 明說 U6 自我測試「cannot run on a hosted runner」。Windows 加固（桌面隔離、剪貼簿競態）的實機效果只有人跑過才算數；這一列完成前不發新的 fork release | 維護者在隔離 Windows 桌面執行 `powershell -NoProfile -File scripts\run-windows-e2e-ci.ps1`（它會先建置、執行 U6，再跑 `Run-E2E.ps1`）；結果摘要記進 `docs/fork/DECISIONS.md`。hosted smoke 的綠燈不計入本列 | 維護者 | `tests/e2e-windows/README.md`；`scripts/run-windows-e2e-ci.ps1`；`.github/workflows/windows-hosted-stability.yml` |

## 中期：等條件成立再做
| 項目 | 觸發條件 | 驗收方式 | 建議執行者 | 證據 |
| --- | --- | --- | --- | --- |
| 跟上游升級 `zbus` 到 6 並移除 `deny.toml` 的三筆 RUSTSEC 例外 | 上游 `crates/linux` 改用 zbus 6（`git log upstream/main -- crates/linux/Cargo.toml`） | `crates/linux/Cargo.toml` 的 zbus 不再是 5.x（目前 `=5.19.3`）；`deny.toml` 的 `RUSTSEC-2026-0370` 至 `0372` 刪除；`.github/dependency-deferrals.json` 的 `zbus` 條目刪除；`cargo deny check` 通過 | Claude Sonnet | `deny.toml:5-7`（理由原文：zbus 5.19 是有 blocking API 的最新版）；`.github/dependency-deferrals.json`（deferral 在 crates.io 超過 6.5.0 時自動失效，失效後照 ADR-013 重查上游釘版再續）；2026-11-21 對照 crates.io 中繼資料：5.19.0 是最新的 5.x 且有 `blocking-api` feature，6.5.0 沒有，`crates/linux/src` 有 27 處 `zbus::blocking`；上游 `main` `e8934a5e` 仍釘 `=5.19.0`；zbus 6 的 changelog 本身沒讀 |
| 上游升級或 deferral 失效時處理依賴新鮮度剩下的 5 筆擱置：Cargo `futures-util =0.3.33`（最新 0.3.34），以及 Actions `download-artifact` v8.0.1（最新 8.0.2）、`setup-node` v7.0.0（7.1.0）、`setup-python`（ci.yml 的 v7.0.0，7.1.0）、`upload-artifact` v7.0.1（7.0.2） | 上游 `main` 升了這些釘版，或 `Dependency freshness` 因出現更新版而轉紅（deferral 失效）。這些檔案歸上游（`crates/linux`、上游 workflow），在本 fork 改或合併動到它們的 Dependabot PR，日後同步都會衝突 | 上游已升：經 commit 軸同步後刪掉對應 deferral。上游沒升而 deferral 失效：重查 `git grep <名稱> upstream/main` 的釘版，仍相同就把 `deferredLatest` 與查核日期更新（ADR-013 的做法）；`python tools/check_dependency_freshness.py --strict` exit 0，且每筆 deferral 都寫了當次查到的上游 commit | Claude Sonnet | 2026-11-21：`--strict` exit 0，6 筆 `DEFERRED`（這 5 筆加 `zbus`）、0 筆 `REVIEW UPDATE`；上游 `main` `e8934a5e` 的釘版與本 fork 相同；`rustix` 已是 `=1.1.6`（等於最新）、`codeql-action` 已重釘 v4.39.4，兩者不再擱置（`docs/fork/DECISIONS.md` ADR-013）；跑檢查要帶 `GITHUB_TOKEN`，匿名被限速時 Actions 列會變 `CHECK FAILED` |
| 把上游 PR 軸的 Windows 修正回貢上游 | 維護者在**當次對話**明確同意回貢 | PR 開在 `vercel-labs/agent-desktop` 前先讀 `FORK.md` 第 1 節；回貢標記 `# upstream-ok:` | 維護者 | `FORK.md` 第 1 節「回貢判準」 |

## 刻意不做
| 不做什麼 | 理由 | 什麼情況下重新考慮 |
| --- | --- | --- |
| 沒有逐筆審過就把 `reviewed_pr_through`／`reviewed_issue_through` 設成上游目前最大號 | 沒有人審過，設了就是假稱已審；堆疊 PR 還讓「已合併」不等於已在本 fork。2026-11-02 設成 #476／#465 是因為 142 筆未合併 PR 已逐筆取檔案清單比對、81 筆 issue 只用標題分類（ADR-007 記了這個限度） | 不重新考慮；之後的水位同樣要先審再推進 |
| 開上游分支軸（`check_branches`） | 上游有 177 個分支，多數是功能與堆疊分支，報告會被淹沒；落到 `main` 的內容會在上游下一個 release 時經 commit 軸抵達（`track: release`） | 上游開始用長期維護的 release 分支（例：security backport） |
| 在本 fork 內直接改 `crates/linux/Cargo.toml` 的釘版或上游 workflow 的 action 版本來讓新鮮度變綠 | 那些檔案歸上游，改了日後上游同步全是衝突；升級靠 Dependabot 與上游同步 | 上游停止維護這些檔案 |
| 讓新鮮度檢查讀 `apps/docs`（上游的文件站）與 `npm/package.json` | 文件站本 fork 不部署（`gh api repos/SanHsien/agent-desktop/deployments` 為 0、Pages API 回 404）；Dependabot 版本更新沒涵蓋它，安全告警 2026-11-03 已駁回（`docs/fork/DECISIONS.md` ADR-006 第 5 點）；`npm/package.json` 沒有任何依賴，讀它是裝飾 | 本 fork 開始自己部署文件站，或 `npm/package.json` 出現依賴 |
| 對上游做任何 push、PR、issue | `FORK.md` 第 3 節：`upstream` 只追蹤不推送 | 維護者在當次對話明確說要回貢 |
| 壓縮歷史 | ADR-001 決定保留完整歷史以便跟進上游 | 不重新考慮 |

## 維護方式
個人 fork，在 `main` 上做。依賴由 Dependabot（cargo、npm、github-actions）與每月 `Dependency freshness` 追蹤；上游由每週 `Upstream check` 追蹤，檢查器是艦隊的標準版（正本在 `repo-fleet-ops` 的 `tools/canonical/check_upstream_updates.py`），不在這裡改程式、只改 `tools/upstream_baseline.json`。合併前 `pwsh -NoProfile -File tools/dev_check.ps1 -Full`，Rust 部分在 Windows 以 `cargo fmt --all -- --check`、`cargo clippy -p agent-desktop-core -p agent-desktop-windows -p agent-desktop -p agent-desktop-ffi --all-targets -- -D warnings`、`scripts/cargo-test-isolated-home.sh test ...`（`--lib`、`-p agent-desktop`、`-p agent-desktop-ffi --tests`）驗證。包裝腳本會自行清掉 `AGENT_DESKTOP_HOME` 等狀態覆寫變數，使用者環境設了它也不必手動 `unset`（ADR-013「環境陷阱」已標記解決）。上游持有的檔案（`crates/`、`src/`、`apps/`、`npm/`）保留 `docs/DIVERGENCE.md` 列出的差異，合併時依逐檔移除條件審查。
