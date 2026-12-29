# 產品檔案與上游的差異

Base: `e00ed7ab4b53e5dbbe2a01600783b33ca97fbd29`

基準為上游 v1.4.1 release commit `chore(release): 1.4.1`（2026-12-25 自 v1.2.0 的 `2b0a7334` 移來，見 ADR-018）。本表只列 `crates/`、`src/`、`apps/`、`npm/` 的差異；fork 維護文件、工具與 workflow 見 [FORK.md](../FORK.md)。

## 檢查與移除

```powershell
python tools/check_divergence.py
python tools/check_divergence.py --target HEAD
git diff --name-only --no-renames "$(git merge-base upstream/main HEAD)" HEAD -- crates src apps npm
```

預設檢查工作樹，包含產品目錄內未被忽略且尚未追蹤的檔案；`--target HEAD` 只檢查 commit。檢查器預設一律以上方釘住的 Base 為比較基準，不連網、不讀 `upstream/main`，所以有沒有 upstream remote 結果都相同；完整歷史必須包含該 commit。上游合併進來後舊 Base 會把上游檔案列為 `unlisted`，須同步更新 Base 與清單。可用 `--base <ref>` 明確指定比較基準（手動比對上游時用 `git merge-base upstream/main HEAD`，不要對移動中的 `upstream/main` 做兩點比較），無法解析時不退回其他基準。

```text
Git 產品差異清單 + 表格
          |
          +-- 路徑相同、每列有理由及移除條件 -> exit 0
          +-- 漏列或多列                     -> exit 1
          +-- 格式錯誤、Git 或讀檔失敗       -> exit 2
```

`--no-renames` 讓重新命名的舊、新路徑都接受審查。上游 ref 改變後，先逐檔重審，再更新 Base 與表格。上游已有等效行為且相應 Windows 測試通過，才能移除功能差異；測試放寬、特權不足跳過與忽略清理錯誤並非產品修正，移除條件另外列明。格式或拆檔差異可以在保留測試覆蓋與 source rules 通過時取回上游內容。

## 逐檔清單

| Path | Reason | Removal condition |
| --- | --- | --- |
| `apps/docs/content/docs/commands/app-window.mdx` | launch 的 `APP` 與 `--cwd` 說明加上：Windows 拒絕網路與裝置路徑、`--cwd` 只傳可信目錄（它決定新程序先載入哪份 DLL）、MCP 用戶端不能設 `cwd`，見 ADR-011 | 上游文件涵蓋同樣的警示，或本 fork 取回上游版本 |
| `apps/docs/content/docs/guides/mcp.mdx` | Security 段改寫：MCP 用戶端等同使用者而非沙盒，列出 `--allow-launch`、`--allow-batch`、`--allow-file-write`、`--allow-cdp` 與永遠生效的限制（`force` 不提供、檔案路徑限制在 session 輸出目錄），見 ADR-011 | 上游 MCP 伺服器自帶等效預設關閉的限制與文件，或本 fork 取回上游版本 |
| `apps/docs/package.json` | `next` 16.4.3 升到 16.4.5（Dependabot #1），修 Next.js `use cache` 跨租戶資訊外洩與快取汙染等安全公告（GHSA-mfr8-8qww-v76h、GHSA-vc7v-qv4w-wrv8、GHSA-vvgp-ww4w-46vf） | 上游 `apps/docs` 的 `next` >= 16.4.5 |
| `apps/docs/pnpm-lock.yaml` | minimatch 10.2.6 升到 11.0.5、`@vercel/geistdocs` 底下的 glob 11.1.0 升到 14.0.4，以修 Dependabot 告警 #5（minimatch < 11.0.1 受影響），見 ADR-010；另隨 `apps/docs/package.json` 把 `next` 解到 16.4.5 | 上游 `apps/docs` 的 lockfile 已解到 minimatch >= 11.0.1 與 `next` >= 16.4.5，且 glob 版本宣告 minimatch ^11 |
| `apps/docs/pnpm-workspace.yaml` | `overrides` 加 `@vercel/geistdocs>glob: 14.0.4` 與 `minimatch: 11.0.5`（兩者必須一起，只升 minimatch 會讓 glob 11 的萬用字元靜默回空），見 ADR-010 | `@vercel/geistdocs` 自行依賴 glob >= 14 且 `@ts-morph/common` 宣告 minimatch >= 11.0.1，兩條 override 可刪 |
| `crates/core/src/context/context_tests.rs` | `trace_on_session_writes_segment_without_explicit_trace_flag` 最多試 20 次；紀錄只等鎖 50 毫秒，CI 忙時單次會放棄 | 上游同名測試不再依賴單次搶到鎖 |
| `crates/core/src/lib.rs` | 匯出共用的 Windows 網路與裝置路徑判斷 | 上游提供等效共用判斷 |
| `crates/core/src/ref_action/presentation_shared_cursor_tests.rs` | `a_command_in_another_session_travels_without_waiting` 改為由本執行緒持有另一工作階段游標鎖、不再以 400 ms 牆鐘門檻判定；完成即證明未等待該鎖 | 上游同名測試採用等效的確定性斷言，且 Windows core 測試通過 |
| `crates/core/src/refs/recorded_window.rs` | ref 沒有記錄 window id 時，同 pid 與同 generation 有多個視窗就回 `AMBIGUOUS_TARGET`（`saved_ref_window_ambiguous`），不取第一個 | 上游在無 window id 時同樣拒絕多個候選視窗 |
| `crates/core/src/refs/resolve_saved_ref_window_tests.rs` | 新增無 window id 且兩個同 generation 視窗時拒絕為 `AMBIGUOUS_TARGET` 的測試 | 上游涵蓋同樣斷言 |
| `crates/core/src/session/tree.rs` | 非 Unix session 根目錄也經 `ensure_private`，避免只保護 trace 子目錄 | 上游在建立 session 時同樣保護根目錄，Windows session 測試通過 |
| `crates/core/src/system/mod.rs` | 註冊不存取檔案系統的 Windows 路徑判斷模組 | 上游提供等效共用判斷 |
| `crates/core/src/system/windows_path.rs` | CLI 檔案與 launch 共用路徑判斷；NT 與延伸前綴只接受絕對磁碟路徑 | 上游提供等效路徑限制 |
| `crates/core/src/system/windows_path_tests.rs` | 拒絕 NT UNC、GLOBALROOT、裝置與相對磁碟路徑，保留本機路徑 | 上游提供等效路徑測試 |
| `crates/ffi/tests/common/mod.rs` | Windows FFI 隔離目錄移除繼承 ACL，授權 SYSTEM、Administrators 與 Owner Rights | 上游 fixture 能在 Windows 原生環境建立被私有檔案檢查接受的隔離目錄 |
| `crates/linux/Cargo.toml` | zbus 由 5.19.0 升到 5.19.1，修掉會斷開 D-Bus 的漏洞（ADR-019） | 上游改釘 5.19.1 以上 |
| `crates/windows/src/input/clipboard/clipboard_bytes.rs` | UTF-16 解碼改用固定大小 `as_chunks`，對齊 clippy 要求 | 上游解碼保留尾端不完整位元組的行為，且 clippy 與剪貼簿測試通過 |
| `crates/windows/src/input/clipboard/clipboard_files_tests.rs` | HDROP 測試的 UTF-16 解碼同步改用 `as_chunks` | 上游測試具有相同對齊與 round-trip 覆蓋，clippy 通過 |
| `crates/windows/src/system/capture/capture_envelope_parity_tests.rs` | scaled display 截圖測試的 deadline 由 10 s 改為 60 s（健康路徑不變，僅斷言 scale 與 owner 對應） | 上游測試在同類 Windows 負載下以原預算穩定通過 |
| `crates/windows/src/system/capture/capture_routing_parity_tests.rs` | 新增 HomeIsolation 於外部存在 AGENT_DESKTOP_HOME 時維持目錄隔離之單元測試 | 上游具備等效之 AGENT_DESKTOP_HOME 測試隔離回歸覆蓋，且 capture routing 測試通過 |
| `crates/windows/src/system/capture/capture_test_support.rs` | capture 測試的隔離目錄明設私有 ACL，避免環境繼承權限影響測試 | 上游隔離目錄能通過 Windows 私有目錄驗證與 capture 測試 |
| `crates/windows/src/system/capture/capture_window.rs` | 空影格檢查改用固定大小像素區塊，對齊 clippy 要求 | 上游保留空影格判定語意，capture 測試與 clippy 通過 |
| `crates/windows/src/system/cursor_overlay/text_tests.rs` | 用 `fill` 填入卡片像素，取代逐像素賦值以符合 clippy | 上游測試保持相同像素輸入且 clippy 通過 |
| `crates/windows/src/system/interaction_lease/directory_tests.rs` | 缺少 SeRestorePrivilege 時跳過兩項異主目錄測試，並忽略部分清理錯誤；這會減少該環境的測試覆蓋。`…denies_write_dac…` 改成先換擁有者再收緊權限，因為上游的順序在本 fork 的 runner 上 `icacls /setowner` 會失敗 | 上游 fixture 可在無特權環境驗證拒絕行為，或保留可稽核的跳過理由及清理方式 |
| `crates/windows/src/system/interaction_lease/tests.rs` | lease scratch 目錄明設私有 ACL，避免繼承權限干擾 | 上游 scratch 目錄在 Windows 原生環境通過 lease 私有目錄測試 |
| `crates/windows/src/system/launch.rs` | `absolute_cwd` 同樣拒絕網路與裝置命名空間路徑（工作目錄在 DLL 搜尋順序前段，且指向 UNC 會對遠端發 SMB）；新增 `launch_cwd_tests` 模組宣告 | 上游 `absolute_cwd` 同樣拒絕非本機磁碟路徑 |
| `crates/windows/src/system/launch_app_paths.rs` | `App Paths` 登錄值若是網路或裝置路徑，在開檔前就略過；每個使用者自己的機碼任何程式都能寫，見 ADR-018 | 上游的 `App Paths` 解析同樣拒絕網路路徑 |
| `crates/windows/src/system/launch_app_paths_tests.rs` | 新增登錄值為網路或裝置路徑時略過的測試 | 上游涵蓋同樣斷言 |
| `crates/windows/src/system/launch_cwd_tests.rs` | 新增 `absolute_cwd` 拒絕網路與裝置路徑、保留本機 verbatim 路徑的測試（`launch_tests.rs` 已 392 行，放不下） | 上游測試以符合 400 行限制的佈局涵蓋相同斷言 |
| `crates/windows/src/system/launch_lease_isolation_tests.rs` | 子程序環境傾印明確使用 cmd /U 與嚴格 UTF-16LE 解碼，並驗證非 ASCII 值，避免將本機碼頁誤當 UTF-8 | 上游具備與碼頁無關的子程序 lease key 隔離測試，且在碼頁 950 與 65001 通過 |
| `crates/windows/src/system/launch_path.rs` | launch 與 CLI 檔案參數共用 core 判斷，NT 前綴只接受絕對磁碟路徑；launch 識別字拒絕 UNC、`\\?\UNC\`、`\\.\` 等裝置命名空間與其正斜線寫法（只認 `X:\` 與 `\\?\X:\`），在 `is_file` 之前回 `INVALID_ARGS`；`is_file` 對 `\\server\...` 會發 SMB 而洩漏 NetNTLM，並可執行遠端 exe。獨立覆核發現，見 ADR-011 | 上游 `launch_identifier` 與 `resolve_executable` 同樣在碰檔案系統前拒絕非本機磁碟路徑，且網路路徑測試通過 |
| `crates/windows/src/system/launch_path_network_tests.rs` | 新增網路與裝置路徑拒絕測試：識別字、`resolve_executable`（確認回 `INVALID_ARGS` 而非 `APP_NOT_FOUND`，即未碰檔案系統）、偵測函式與本機 verbatim 路徑仍可用 | 上游以符合 400 行限制的佈局保留相同覆蓋 |
| `crates/windows/src/system/private_file/dacl.rs` | 驗證既有 ACL 時接受 Owner Rights 與 Creator Owner SID；建立時的授權集合不變 | 上游涵蓋這兩種 SID 並仍拒絕其他主體，私有檔案 ACL 測試通過 |
| `crates/windows/src/system/private_file/tests.rs` | private-file scratch 目錄明設 ACL，包含 Owner Rights 與目前使用者 | 上游 fixture 可建立與驗證相同安全邊界的私有目錄 |
| `crates/windows/src/system/window/window_ops_tests.rs` | 持續不一致的重試預算測試 deadline 由 10 s 改為 60 s，不改變重試次數或拒絕碼 | 上游在同類 Windows 負載下以原預算穩定通過 |
| `crates/windows/src/tree/hit_test/envelope_tests.rs` | occluded headed auto-wait 測試預算由 80 改為 1000 ms，仍驗證 ACTION_FAILED 與 not_delivered | 上游在同類 Windows 負載下用原預算穩定驗證相同合約，或改用確定性同步 |
| `crates/windows/src/tree/surface_inventory_tests.rs` | 無視窗程序 fixture 改找任何可讀 generation token 的程序，移除固定系統程序名稱限制 | 上游 fixture 不依賴特定程序名稱且仍驗證空 inventory |
| `src/command_policy/file_path.rs` | Windows CLI 檔案路徑使用 core 共用詞法檢查，拒絕 UNC、NT 遠端前綴與裝置命名空間 | 上游提供相同路徑限制與測試 |
| `src/command_policy/file_path_tests.rs` | 保留本機相對、磁碟與延伸磁碟路徑，並驗證 UNC、裝置路徑與 batch 檔案參數拒絕的測試 | 上游提供相同路徑限制與測試 |
| `src/command_policy/mod.rs` | Windows `preflight` 先共用檔案路徑檢查拒絕 UNC 與裝置命名空間，再呼叫 `mcp::restrictions::enforce`：由 MCP 伺服器啟動的子行程在動作前拒絕 force、launch、batch、檔案路徑等超出限制的指令；batch 的每個項目走同一個 `preflight`，所以 batch 無法繞過 | 上游 MCP 伺服器在子行程端強制等效限制，或本 fork 取回上游版本 |
| `src/command_policy/tests.rs` | Windows UNC 路徑在權限檢查與檔案存取前拒絕的回歸測試 | 上游提供相同路徑限制與測試 |
| `src/main.rs` | Windows 全域 trace、debug 截圖與指令檔案路徑在命令初始化前檢查；`sandbox exec` 走上游的提前分支，執行前先查 MCP 限制（ADR-018） | 上游在相同邊界拒絕 UNC 與裝置路徑 |
| `src/mcp/bound_session_tests.rs` | `catalog::tools` 多一個限制參數，測試傳入全部允許 | 隨 `src/mcp/catalog.rs` 取回上游而移除 |
| `src/mcp/call.rs` | 子行程啟動時帶入 `ChildSetup`（全域旗標加上 MCP 限制的環境變數），取代單純的 `globals`（函式參數不得超過 5 個） | 上游 MCP 伺服器把限制傳給子行程，或取回上游版本 |
| `src/mcp/call_tests.rs` | 改用 `ChildSetup`；新增「每個子行程都帶著用戶端限制，`sandbox exec` 也不例外」的測試 | 隨 `src/mcp/call.rs` 取回上游而移除 |
| `src/mcp/catalog.rs` | 工具清單與 schema 依 `Restrictions` 過濾（隱藏 launch、batch、session gc、`force`、`cwd`、未開啟的檔案與 cdp 參數）；相對檔案路徑改寫到 session 輸出目錄；trace export 預設輸出路徑落在該目錄 | 上游 MCP 目錄自行過濾危險工具與參數，或取回上游版本 |
| `src/mcp/catalog_tests.rs` | 測試輔助 `tools()` 改為全開限制；新增「每個路徑型參數都有檔案限制或不提供」與「預設目錄不含 launch、batch、session gc」測試 | 隨 `src/mcp/catalog.rs` 取回上游而移除 |
| `src/mcp/confinement.rs` | 新檔：MCP 限制的路徑與參數檢查——輸出目錄內判定（輸出目錄不存在或無法解析即拒絕；逐層不跟隨連結地走過輸出目錄之下的每個部件，symlink 或 junction 等 reparse point 即使懸空也拒絕；拒絕保留裝置名與尾端點或空白與串流）、launch 環境變數（inspector 類與 PATH 類）與 debug 端點的子字串掃描，見 ADR-011 的推送前審查修正 | 隨 `src/mcp/restrictions.rs` 取回上游或上游自帶等效檢查而移除 |
| `src/mcp/confinement_endpoint_env.rs` | 新檔：`NODE_OPTIONS`、`WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS` 與 Java／OpenJ9 選項變數在 `--allow-cdp` 下只准偵錯端點的值檢查（含 JDWP 子選項白名單）；自 `confinement.rs` 拆出以守每檔行數上限 | 隨 `src/mcp/confinement.rs` 移除 |
| `src/mcp/confinement_endpoint_env_tests.rs` | 新檔：`WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS` 與 Java／OpenJ9 選項變數只准偵錯端點的白名單（含 JDWP 子選項），以及執行環境位置變數的封鎖，先紅後綠 | 隨 `src/mcp/confinement.rs` 移除 |
| `src/mcp/confinement_env_tests.rs` | 新檔：launch 環境變數（程式載入、profiler、Git 設定注入）與 Firefox debugger 參數的測試，先紅後綠，含誤擋邊界 | 隨 `src/mcp/confinement.rs` 移除 |
| `src/mcp/confinement_node_options_tests.rs` | 新檔：`NODE_OPTIONS` 只准 inspector 端點選項的白名單，與 `--snapshot-blob` 等會取代主程式的 Node 選項，先紅後綠 | 隨 `src/mcp/confinement.rs` 移除 |
| `src/mcp/confinement_tests.rs` | 新檔：confinement 的測試，含環境變數、嵌入式開關、PATH 類變數、close-app force、裝置名與不存在的輸出目錄、懸空 junction 與以 junction 命名的輸出檔 | 隨 `src/mcp/confinement.rs` 移除 |
| `src/mcp/exposure.rs` | 新檔：決定哪些工具與參數在某組限制下公開、哪些參數是檔案路徑、相對路徑如何改寫（`catalog.rs` 已接近 400 行） | 隨 `src/mcp/catalog.rs` 取回上游而移除 |
| `src/mcp/exposure_tests.rs` | 新檔：公開範圍與路徑改寫測試 | 隨 `src/mcp/exposure.rs` 移除 |
| `src/mcp/mod.rs` | `mcp` 子命令加四個 `--allow-*` 旗標；`serve` 解析限制並傳給子行程，session 不存在時拒絕 `--allow-file-write`；INSTRUCTIONS 說明預設關閉與「不是沙盒」；`Server` 改持有 `ChildSetup` | 上游 MCP 伺服器提供等效旗標與說明，或取回上游版本 |
| `src/mcp/mod_tests.rs` | 測試伺服器改用預設（全關）限制與 `ChildSetup` | 隨 `src/mcp/mod.rs` 取回上游而移除 |
| `src/mcp/restrictions.rs` | 新檔：MCP 限制的資料模型、環境變數編解碼，與對 `Commands` 的檢查（force、launch、batch、session gc、檔案路徑、DevTools 與 inspector 參數）；路徑檢查含 `..`、UNC、junction 與 symlink 逃逸；2026-12-25 起 `sandbox` 除 `list`／`status` 外需 `--allow-sandbox`（ADR-018） | 上游以型別層限制 MCP 可達的指令並涵蓋相同拒絕，或取回上游版本 |
| `src/mcp/restrictions_tests.rs` | 新檔：每項限制的測試，含 batch 項目、junction 逃逸與環境往返 | 隨 `src/mcp/restrictions.rs` 移除 |
| `src/mcp/startup.rs` | 新檔：`mcp` 的 `--allow-*` 旗標定義與限制解析（`mod.rs` 的行數預算） | 隨 `src/mcp/mod.rs` 取回上游而移除 |
| `src/mcp/startup_tests.rs` | 新檔：旗標與 session 輸出目錄解析測試 | 隨 `src/mcp/startup.rs` 移除 |
| `src/tests/cli_batch_session_end_tests.rs` | 從 `cli_process.rs` 拆出 batch session-end 測試以符合 400 行限制 | 上游以符合 source rules 的佈局保留相同 session-end 覆蓋 |
| `src/tests/cli_process.rs` | Windows CLI scratch 目錄明設私有 ACL；batch session-end 測試拆到相鄰模組並公開 helper | 上游提供可用的 Windows 隔離目錄，並保留 batch 測試覆蓋及 400 行限制 |
| `src/tests/main_tests.rs` | 全域 trace 與 debug 截圖路徑在命令初始化前拒絕 UNC 的測試 | 上游提供相同路徑限制與測試 |
| `src/tests/mcp_process.rs` | 新增行程層測試：預設清單不含 launch、batch、session gc；force 與未列出的工具在執行前被拒；子行程在受限環境下回 `POLICY_DENIED`；`--allow-file-write` 無 session 時結束 | 上游行程測試涵蓋同樣的預設關閉行為 |
| `src/tests/mcp_process_restrictions.rs` | 從 `mcp_process.rs` 分出的限制測試（含 `--allow-sandbox`），讓單檔不超過 400 行 | 上游行程測試涵蓋同樣的預設關閉行為 |
| `src/tests/screen_sample.rs` | 螢幕像素測試改用固定大小 `as_chunks`，對齊 clippy 要求 | 上游保持相同 BGR 像素比對語意，螢幕取樣測試與 clippy 通過 |
