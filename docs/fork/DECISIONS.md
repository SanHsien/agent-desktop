# 架構決策記錄 (Architecture Decision Records)

本文件記載 `SanHsien/agent-desktop` 的關鍵架構決策（ADR）。

---

## ADR-001: 維持完整 Git 歷史與雙 Remote 架構

- **日期**：2026-11-01
- **狀態**：Accepted
- **脈絡**：需要維護個人 fork 並隨時跟進 Vercel Labs 上游更新，同時避免誤推上游或遺失 commit 追溯力。
- **決策**：
  1. 完整保留 upstream Git 歷史，不採 squash / orphan 獨立歷史。
  2. 設定 `origin` 指向 `SanHsien/agent-desktop`，`upstream` 指向 `vercel-labs/agent-desktop`。
  3. 強制使用 `gh repo set-default SanHsien/agent-desktop` 釘死 CLI 目標，防止 `gh pr create` 或其他指令誤打上游。

---

## ADR-002: Windows UIA 無障礙樹與 PowerShell 單引號防雷規範

- **日期**：2026-11-01
- **狀態**：Accepted
- **脈絡**：
  - Windows 11 下，Agent 操作桌面若依賴視覺截圖，Token 成本極高且容易座標漂移。
  - 在 PowerShell 下，`@ref`（如 `@s8f3k2p9:e12`）會觸發 PowerShell 的 Splatting 展開運算子，未加引號的參數會被吞噬導致命令失敗。
- **決策**：
  1. 將 Windows UI Automation 原生無障礙樹作為首選操控途徑。
  2. 在全域規範、Prompt 範本與技能說明中強制要求：所有傳入命令列的 Ref 必須以單引號包裹（`'@s8f3k2p9:e12'`）。

---

## ADR-003: 全系統跨 Agent 技能發布與 SSOT 整合

- **日期**：2026-11-01
- **狀態**：Accepted
- **脈絡**：維護者擁有 Antigravity、Claude Code、Codex、Hermes 四大主力 Agent，必須讓所有 Agent 能無差別調用 `agent-desktop`。
- **決策**：
  1. 在 `SanHsien/agent-assets` 登記核准技能 `skills/agent-desktop/SKILL.md` 與知識文件 `knowledge/agent-desktop-os-accessibility-tree.md`。
  2. 發布至全域技能目錄 `~/.gemini/config/skills/agent-desktop/SKILL.md`。
  3. 本地原生二進制預先安裝並校驗 SHA-256 Checksum（`npm/bin/agent-desktop-win32-x64.exe`），提供毫秒級無延遲呼叫能力。

---

## ADR-004: GitHub Workflows 發布防護加固

- **日期**：2026-11-02
- **狀態**：Accepted
- **脈絡**：上游 `release.yml` 與發布作業在 main 分支更新時會自動觸發，在 fork repo 上執行可能因缺少官方 Secrets 或權限失敗。
- **決策**：
  在 `.github/workflows/release.yml` 等發布 workflow 中加入 `if: github.repository == 'vercel-labs/agent-desktop'` 守衛條件，確保 fork 上的日常維護推送不會觸發意外的 npm 或 release 構建失敗。

---

## ADR-005: 上游水位的起點與檢查器來源

- **日期**：2026-11-02
- **狀態**：Accepted
- **脈絡**：本 fork 納入艦隊治理時，需要一個誠實的「已審到哪」。實查（2026-11-02）：本 fork 是 `upstream/main` `9eb9b296` 加 7 個自己的 commit（`git rev-list --left-right --count HEAD...upstream/main` 為 `7 0`）；上游 PR 381 筆、issue 81 筆從未審過；上游會把堆疊 PR 合進非 `main` 的分支（#445、#447 合進 `laf/identity-linux-windows`），所以已合併的 PR 號碼不能當成「已在本 fork」的證據。
- **決策**：
  1. `reviewed_through` 設在分叉點 `9eb9b296`（commit 軸沒有待審）。
  2. `reviewed_pr_through` 與 `reviewed_issue_through` 從 0 開始，分批審完才提高；不把它們設成上游目前最大號。**（已被 ADR-007 取代：審完後水位設為 PR #476、issue #465；這一點保留作當時判斷的紀錄。）**
  3. 檢查器用艦隊標準版（目前與 `repo-fleet-ops` 的正本同版，sha1 `c484ddbc…`；正本更新後再換），不在本 fork 改程式；差異只放 baseline（`decision_log` 指向本檔）。
  4. 不開上游分支軸：上游有 177 個分支，落到 `main` 的內容會經 commit 軸抵達。

---

## ADR-006: 依賴新鮮度只讀 Cargo 與 Actions 的宣告

- **日期**：2026-11-02
- **狀態**：Accepted
- **脈絡**：Dependabot 看的是 lock 的移動，不回答「宣告的下限是否悄悄變舊」。本 fork 的 `npm/package.json` 沒有任何依賴，`apps/docs` 是上游的文件站，本 fork 不部署（`gh api repos/SanHsien/agent-desktop/deployments` 為 0、Pages API 回 404），不讀它的理由只有這一條。Dependabot 版本更新沒涵蓋它（`.github/dependabot.yml` 只有 cargo、npm `/npm`、github-actions），但安全更新是開的：2026-11-02 `apps/docs/pnpm-lock.yaml` 有 4 筆 open alert（minimatch、glob 為 medium，katex、esbuild 為 low），`296ef839` 上 4 個 `npm_and_yarn in /apps/docs` 更新 job 全 failure（log 只有 updater error，細節需要 repo 寫入權限）。處理結果見下方決策第 5 點。
- **決策**：
  1. `tools/check_dependency_freshness.py` 讀根目錄 workspace 與各成員的 `Cargo.toml`（含 target 限定的依賴）對 crates.io，以及 `.github/workflows/*.yml` 的 action 釘版對 GitHub Releases。
  2. 紅燈只有兩條出口：宣告行的 `# freshness-hold:`（常態政策），或 `.github/dependency-deferrals.json`（已評估、這個月不升，超過 `deferredLatest` 自動失效）。調高下限來消音不算。
  3. 目前的 deferral 共 9 筆，每筆的 `deferredLatest` 是 2026-11-02 讀 crates.io／GitHub Releases 的當日最新版，registry 超過它就自動失效。`zbus`：`crates/linux` 釘 `=5.19.0`，`deny.toml` 記載 5.19 是有 blocking API 的最新版；理由取自 `deny.toml`，未對照 zbus 6 changelog。`futures-util`（`=0.3.33`，最新 0.3.34）、`rustix`（`=1.1.5`，最新 1.1.6）也是 `crates/linux/Cargo.toml` 的精確釘版。`actions/download-artifact`、`setup-node`、`setup-python`、`upload-artifact`、`github/codeql-action/init`、`analyze` 是 `ci.yml`、`codeql.yml`、`release*.yml`、`supply-chain.yml`、`windows-capability-probe.yml` 的釘版。後兩類沒有 `deny.toml` 那樣的專屬理由，擱置的依據只有一條：宣告所在的檔案與上游 `main` 逐字相同（`git diff upstream/main HEAD --stat -- crates/linux .github/workflows` 只列出本 fork 自己的 4 個 workflow，沒有 `crates/linux`；`release.yml` 的差異是 ADR-004 的一行 guard，不在釘版行）。
  4. 上游持有檔案裡落後的釘版（第 3 點列的 8 筆非 `zbus` 項目）不在本 fork 改，也不合併動到這些檔案的 Dependabot PR（合併它與手改一樣會在日後上游同步時衝突）；等上游升級後經 commit 軸同步，等待期間以第 3 點的 deferral 擱置，並由 `ROADMAP.md` 追蹤。fork 的 Dependabot version updates 是否開啟尚未實查，不作為出口。
  5. `apps/docs` 的 Dependabot 安全告警（2026-11-02 的 #1 esbuild、#2 katex、#3 glob、#4 minimatch）於 2026-11-03 以 `tolerable_risk` 駁回：該站是上游的文件站，本 fork 不建置、不部署（deployments 0、Pages 404），四個安全更新 job 皆為 `security_update_not_possible`（可解析版本上限低於修補起點），手動升級會改到上游持有的 `apps/docs` 而在同步時衝突。重新評估條件：本 fork 開始建置或部署 `apps/docs`，或上游自行升級到修補版本後經 commit 軸同步。

---

## ADR-007: 第一次上游審查與維護工具（2026-11-02）

- **日期**：2026-11-02
- **狀態**：Accepted
- **取代**：ADR-005 第 2 點（PR／issue 水位從 0 起算）。ADR-005 第 1 點的 commit 軸起點 `9eb9b296` 仍成立，但 baseline 的 `reviewed_through` 改記 release `a47ed664`（`track: release`）；第 3、4 點不變。
- **快照**：上游 `main` `9eb9b296`（本 fork 的 merge base，behind 0）；release `v1.0.2`／`a47ed664`；PR 381 筆（merged 239、open 61、closed 未合併 81）；issue 81 筆（open 41、closed 40）；以 `state=all` 讀 API，水位 PR #476、issue #465。
- **方法**：本 fork 與上游差 54 個檔案（`git diff --name-only upstream/main HEAD`，2026-11-02 在 `main` `296ef839`），其中 32 個是 `crates/`、`src/` 的產品檔，不能用「fork 與上游相同」的結構性論證。142 筆未合併 PR 逐筆取檔案清單，和差異檔比對，再讀 Windows 相關與有重疊的項目。已合併但 base 不是 `main` 的 82 筆另依 head 分支追到收口 PR（見表中一列），沒有逐筆比對檔案。同一批 diff 掃隱藏內容（長空白夾內容、`eval(`、`new Function(`、超長 base64）：命中 #442、#365、#226、#170、#60、#53，看過都是 C 標頭、Objective-C 續行或 Markdown 表格的對齊空白，沒有隱藏內容。

| 項目 | 判定 | 證據 | 重看條件 |
| --- | --- | --- | --- |
| commit 軸（到 `9eb9b296`） | 已含 | merge base 即上游 HEAD，無未併入 commit | 新 release |
| #440（已關閉）桌面附掛、EnumWindows 回 0 | 不採用，做法已在 | +46/-3；本 fork `crates/windows/src/system/window/window_enum.rs:81` 已呼叫 `attach_input_desktop()`，`:91-94` 已分辨 `GetLastError`。沒有照抄它退回 `default` 桌面的分支 | Agent 子 shell 又出現 `EnumWindows failed` |
| #367、#366（已關閉）Windows 游標 PNG、caret | 不採用 | 作者自述只跑 clippy、沒在 Windows 跑；與本 fork 只重疊 `crates/windows/Cargo.toml`；同串 #362–#365 同理 | 實際遇到游標圖不更新或 caret 殘留 |
| #456（open）npm 二進位啟動游標 overlay | 監看，釘 head | +32/-2；對應 issue #422（回報者與維護機同為 build 26300）。本機未重現 | 合併、或 head 變動 |
| #400（open）背景 Chromium／Electron 無頭輸入 | 監看，釘 head | +1028/-10，15 個 Windows 檔；對應 issue #395，符合本 fork 用途，但改動大且未合併 | 合併、或 head 變動 |
| #457（open）wait 事件的 hosted app 歸屬 | 等合併 | +11/-2，只動 `signal_inventory.rs`，無重疊 | 下次 release 審查 |
| #442（open，取代已關閉的 #427、#429）身分解析重構 | 等合併 | +7241/-6139；與本 fork 重疊 `hit_test/envelope_tests.rs`、README、AGENTS，合併時會衝突 | 合併後第一次同步 |
| #411（open）私有狀態目錄拒絕存取回 PERM_DENIED | 等合併 | +35/-5，與本 fork 的 `session/tree.rs` 重疊 | 下次 release 審查 |
| 其餘有重疊者：README／AGENTS／`release.yml`／`crates/ffi` 的文件、依賴 bump 與已關閉的舊 PR | 不適用 | 重疊只在本 fork 重寫的文件或已加 guard 的 workflow；#60、#53 已關閉，動到 `crates/ffi` 的只有舊版內容，沒有逐行比對 | 改 `crates/ffi` 時 |
| 其餘未合併 PR（多為 macOS／Linux、CLI 文件） | 不適用或等合併 | 不碰本 fork 差異檔；本 fork 只發 Windows 版 | 下次 release 審查 |
| issue #459（Notepad 無頭輸入被拒） | 監看 | 無 PR；本機未重現 | 上游修復或本機遇到 |
| issue #417（ARM64 結束時崩潰） | 不適用 | 本 fork 只發 x86_64 | 改發 ARM64 |
| 其餘 issue | 不適用或等上游 | macOS／Linux 專屬為主；只用標題分類 | 下次 release 審查 |
| 已合併但 base 不是 `main` 的 PR（82 筆；標題含 `windows`／`win32`／`uia` 的 30 筆，#445、#447 在 baseline 舊 notes 被點名） | 55 筆內容已隨 commit 軸進入；25 筆不適用；2 筆（#445、#447）等合併 | 2026-11-02 唯讀 `gh pr list --state all` 依 head 分支追堆疊。**55 筆**（含標題含 windows 的 28 筆）的最底層收口 PR 已合進 `main`，merge commit 是 `upstream/main` 的祖先：`feat/windows-adapter` 的 32 筆經 #110（`483a31d0`），`ctate/*` 經 #342、#345、#347，其餘經 #67、#77、#93、#137；沒有逐筆驗證堆疊內每個 commit 都在該 merge 之前進入分支。**25 筆**在 `feat/linux-adapter` 的堆疊，收口 PR #298 已關閉未合併；其中標題含 windows 的 #290、#305 內容是 Linux 轉接層，本 fork 只發 Windows 版。**2 筆**（#445、#447）在 `laf/identity-linux-windows`，收口 PR #442 開著，且 base 是 `laf/identity-lean`（其上還有開著的 #441，base `laf/remove-macos-host`），不是 `main`；後面的鏈沒有追完 | #442 合併進 `main`、#298 重開或其分支進 `main`、或 `Upstream check` 在新 release 後列出相關項目 |
| 分支軸 | 不開 | API 列出 177 個上游分支；當時未逐一比對未開 PR 的分支 | 上游開長期分支 |

- **產品差異清單**：逐檔理由、移除條件與比對方式見 [DIVERGENCE.md](../DIVERGENCE.md)；`tools/check_divergence.py` 核對 `crates/`、`src/`、`apps/`、`npm/`，漏列或多列會失敗。
- **水位軌道**：`track: release` 加 `ticket_cutoff: release`。理由見 [`UPSTREAM.md`](UPSTREAM.md) 第 4 節。
- **依賴新鮮度**：另立 [ADR-006](#adr-006-依賴新鮮度只讀-cargo-與-actions-的宣告)。同一天的實查結論：Cargo 與 Actions 共 9 筆落後的新版本屬上游持有的宣告，寫成 `.github/dependency-deferrals.json`。**`apps/docs`** 不讀，理由只有一條：上游的文件站，本 fork 不部署（`gh api repos/SanHsien/agent-desktop/deployments` 為 0、Pages API 回 404）。Dependabot 版本更新沒涵蓋它（`.github/dependabot.yml` 只有 cargo、npm `/npm`、github-actions），但安全更新是開的：4 筆 open alert、4 個失敗的更新 job；2026-11-03 已駁回，見 ADR-006 第 5 點。
- **已知問題：`v1.0.2` tag 與上游同名不同物**。本 fork 的 tag 指向 `5d82883d`（fork 自己的 release，只有 Windows x64），上游是 `a47ed664`。`5d82883d` 的 `crates/`、`src/`、`apps/`、`npm/` 與上游 `main` `9eb9b296`（`a47ed664` 之後的內容）相同，與上游的 `v1.0.2` 差 93 個產品檔（`git diff --name-only 5d82883d a47ed664 -- crates src apps npm`）。`git fetch upstream --tags` 可能因此拒絕更新 tag，所以 [`UPSTREAM.md`](UPSTREAM.md) 改用 `--no-tags`。2026-11-02 已決定改名，見 ADR-008。

---

## ADR-008: fork 的 release 用 `fork-` 前綴

- **日期**：2026-11-02
- **狀態**：Accepted
- **脈絡**：fork 的 `v1.0.2` tag 指向 `5d82883d`，上游的 `v1.0.2` 是 `a47ed664`，同名不同物，讀版本號的人會以為兩者相同。沒有文件或工具引用舊的下載網址（查過本 repo、`ai-inbox`、`agent-assets`）。
- **決策**：release 與 tag 改名 `fork-v1.0.2`，刪除 fork 上的 `v1.0.2` tag；commit、資產與內容不變。不把 `v1.0.2` 強推回上游的 commit：要比對上游 tag 用 `git ls-remote upstream`。之後 fork 的 release 一律用 `fork-` 前綴。維護者授權決定。
- **代價**：`releases/tag/v1.0.2` 與 `releases/download/v1.0.2/*` 的舊連結失效。

---

## ADR-009: 第二次上游審查，合併 v1.2.0（2026-11-10）

- **日期**：2026-11-10
- **狀態**：Accepted
- **觸發**：`Upstream check` 2026-11-09 failure；上游 2026-11-04 發 `v1.2.0`（`2b0a7334`，`git ls-remote upstream 'refs/tags/v1.*'`：`v1.1.0` 為 `d3dc190a`）。
- **快照**：`git fetch upstream --no-tags` 後 `upstream/main` 為 `ab7dfb21`；`git rev-list --left-right --count HEAD...upstream/main` 在審查前為 `19 20`（報告檔寫的 35／36 是相對 baseline `a47ed664` 的數字）。release 軌只審到 `v1.2.0`：release 之後的 4 個 main commit（`5e0491ae`、`b43ac4f6`、`77149fd3`、`ab7dfb21`）留給下一個 release。
- **commit 軸**：檢查器列 32 個 `a47ed664` 之後的 commit；其中 16 個（`0768da4` 至 `9eb9b29`）本來就是本 fork 的 merge base `9eb9b296` 的祖先（`git merge-base --is-ancestor <hash> HEAD` 逐一為真）。其餘 16 個是 `7b69db7`、`b4926b5`、`0dd484f`、`060c83a`、`31b757a`、`d3dc190`、`8b7fa26`、`93ae89e`、`17467da`、`87f4f41`、`6660fba`、`c463bce`、`53e072d`、`97125f6`、`d83bfaf`、`2b0a733`，共 `git diff --shortstat 9eb9b296 2b0a7334` 的產品、文件與依賴變更。
- **決策：合併 `2b0a7334`**（`git merge --no-ff`，不是挑揀）。理由與證據：
  1. 衝突面極小：本 fork 的 34 個產品檔與上游這 16 個 commit 的檔案集合只重疊 `crates/windows/src/tree/hit_test/envelope_tests.rs`（`comm -12` 兩邊的 `git diff --name-only`），該檔自動合併，fork 那一行（occluded 測試預算 80 改 1000 ms）仍在；文字衝突只有 `README.md`。`git merge-tree --write-tree HEAD 2b0a7334` 事先給出同樣結論。
  2. 逐檔差異集合不變：合併後 `git diff --name-only --no-renames 2b0a7334 -- crates src apps npm` 仍是 34 檔，和 `docs/DIVERGENCE.md` 相同，只把 Base 從 `9eb9b296` 改到 `2b0a7334`；`python tools/check_divergence.py` exit 0。
  3. 該 commit 範圍含 ROADMAP 中期列的觸發條件（#442 合進 `main`、上游發 1.1.0）。
- **README 處理**：`README.md` 是 fork 自己的中文版，衝突取 fork 側整份，不採上游改寫；`README.en.md` 是 fork 自己的檔，不受影響。依上游事實補了兩處：`agent-desktop mcp` 與 `--stdin` 的簡短說明（兩份 README 各一段），以及 `ad_init(6)` 改 `ad_init(7)`、範例 envelope `"version": "2.5"` 改 `"2.6"`，對照 `AD_ABI_VERSION_MAJOR`（標頭為 7）與 `ENVELOPE_VERSION`（`crates/core/src/response/output.rs:7`）。`ad_init(6)` 在合併後的 `cargo test -p agent-desktop` 使 `documented_abi_major_matches_the_header` 失敗（`README.md documents ABI major 6`，左 6 右 7），改後通過。
- **這次合併帶來的行為風險（未做 Windows live 驗證）**：#442 刪除 Windows 的 Chrome 修復與路徑回退解析（`crates/windows/src/tree/resolve/resolve_chrome_repair.rs`、`resolve_pair_window.rs` 及 6 個測試檔），改走上游的 capture rule。Windows lib 測試數因此從 1549 筆測試名（合併前，`1543 passed; 0 failed; 6 ignored`）變成 1488 筆（合併後 `1482 passed; 0 failed; 6 ignored`），減少的名稱全在 `tree::resolve::*`（`comm` 比對兩份 `cargo test` 輸出）。單元測試與 fixture 測試通過，但 Chromium／Electron 的 ref 重解析沒有人在真實桌面上跑過。**fork 不得在 live E2E 通過前發新的 fork release**（ROADMAP 有對應列）；維護者本機已安裝的 `npm/bin` 二進位不受這次原始碼合併影響。
- **PR 軸（#477 至 #569，63 筆）**：2026-11-10 唯讀 `gh pr list --state all --limit 400` 取得中繼資料，63 筆逐筆 `gh pr diff` 取回全文並對新增行掃隱藏內容（長空白夾內容、`eval(`、`new Function(`、200 字元以上 base64、零寬與方向控制字元）：命中 #490、#506、#528、#549，看過都是 Markdown／shell 註解對齊空白、Objective-C 續行對齊、檔首 BOM（#549 `scripts/jev/run.integration.test.mjs`），沒有隱藏內容。程式碼層級讀過的只有 #530、#536、#543（Windows 輸入、npm shim、靜態 CRT）、#531、#560、#483 的關鍵片段；其餘依標題加檔案清單分類，**沒有逐行讀**。9 筆合併進 `main`、4 筆合併進堆疊分支、49 筆開著、1 筆關閉未合併（#546，與 #547 同一 head `984f53e2`）。

| 項目 | 判定 | 證據 | 重看條件 |
| --- | --- | --- | --- |
| 已合併進 `main` 的 9 筆：#480、#481、#502、#503、#508、#511、#519、#524、#568 | 已併入（本次合併） | 對應 commit `31b757a`、`17467da`、`060c83a`、`8b7fa26`、`d3dc190`、`93ae89e`、`6660fba`、`87f4f41`、`2b0a733` 皆為 `2b0a7334` 的祖先；#480 動 Windows 3 檔、core 22 檔，#519 是 `agent-desktop mcp` | 下次 Windows live E2E |
| 合併進堆疊分支的 4 筆：#482、#525、#526、#564 | #482、#525：內容隨收口 PR #480、#519 進入；#526、#564：不適用 | #482、#525 的檔案路徑在 `2b0a7334` 都存在（不逐 blob 比對）；#526 收口的 #506 是 macOS VM sandbox 且開著；#564 只動 `crates/macos` 2 檔 | #506 合併；改發 macOS |
| #442（已合併）身分解析重構，帶入 #445、#447 | 已併入（本次合併），見上方風險 | ROADMAP 中期列「同步上游堆疊分支」的觸發條件成立；`0dd484f` 289 檔；#445 的 7 個、#447 的 100 個路徑全在 `2b0a7334` | Windows live E2E、或 Chromium ref 解析回報問題 |
| #530（open，head `6af4b796`）Windows 標點鍵與導覽鍵 extended 旗標 | 等合併，釘 head | 讀過程式碼：`keyboard_event.rs` 加 `KEYEVENTF_EXTENDEDKEY`、`keyboard_map.rs` +73、diff 新增 7 個 `#[test]`；對應 issue #513。fork 有 Windows `press`，但本機沒遇到 | 合併、head 變動、或本機遇到標點鍵被拒／Shift+方向鍵不選取 |
| #543（open，head `f6cdfb22`）靜態連結 MSVC runtime | 等合併，釘 head | 讀過程式碼：`.cargo/config.toml` 加 `+crt-static`、新增 PE 匯入檢查腳本；對應 issue #542。維護者本機已有 VC++ runtime；`.cargo/config.toml` 會改所有 Windows 建置，不在審查中順手改 | 合併、head 變動、或 fork 的 release 在乾淨機器無法啟動 |
| #483（open，head `a70d0177`）hosted app 的 list-apps／close-app | 等合併，釘 head | 讀過程式碼：`frame_identity::agent_facing_owner`；+179/-44，改 `window_ops.rs`、`close.rs`；與 issue #555 同一類 | 合併、head 變動 |
| #561（open，head `524c1d88`）深層觀測與 ref 讀取 deadline | 等合併，釘 head | +998/-63，28 檔含 `crates/windows/src/system/private_file/replace.rs`、`tree/walk/walker.rs`；對應 issue #558 | 合併、head 變動 |
| #560（open，head `e222c6b5`）Windows 儲存層 state-root 擁有者與 private-file 路徑穿越 | 等合併，釘 head | 讀過程式碼片段：`crates/core/src/storage/state_root.rs` +153、`private_file_parent.rs` +83，新增 `windows-sys` 依賴；PR 自稱安全修補，本次沒有重現 | 合併、head 變動 |
| #521、#565、#490、#531、#536 | 等合併 | #521 Chromium 工具列 popover（+371/-13，Windows 17 檔）；#565 選取文字（+3948，91 檔，19 個 Windows 檔）；#490 Dogwood 政策（+8879，100 檔，帶 `crates/policy` 與 Cargo.lock +1530）；#531 `type` 被拒時建議 `set-value`（core + skill）；#536 npm shim 相對路徑（讀過）。體量大或只影響 npm 安裝／文件，未見 fork 的現行問題 | 合併進 `main` |
| #517、#520、#549（`scripts/jev`） | 不適用 | jev 是上游範例腳本，fork 不使用；#549 的檔首 BOM 已確認無害 | fork 開始用 jev |
| 跨平台 core／CLI 修正：#477、#488、#489、#496、#497、#498、#500、#538、#547（#546 為其重複，已關閉）、#523 | 等合併 | 皆在 `crates/core` 或 `src/`、`npm/bin`，標題為競態與狀態讀取修正；不碰 fork 的 34 個差異檔 | 下次 release 審查 |
| macOS 專屬：#484、#485、#493、#495、#499、#501、#504、#505、#506、#528、#541、#544、#551、#553、#556、#566 | 不適用 | 動 `crates/macos`、`tests/native`、Objective-C；#528 有 1 行 `crates/windows/src/system/cursor_overlay/pipe_name.rs` 的重新命名，隨它合併 | 改發 macOS |
| Linux、文件、依賴、CI：#514、#515、#518、#522、#527、#535、#539、#540、#557、#563 | 不適用或等合併 | #515 是 `Cargo.toml` default-members 加 `AGENTS.md` 一行；#539、#540 是上游依賴 bump，依 ADR-006 隨上游同步 | 下次 release 審查 |

- **issue 軸（#478 至 #569，25 筆）**：只用標題與內文是否提到 Windows 分類，沒有逐筆重現。

| 項目 | 判定 | 證據 | 重看條件 |
| --- | --- | --- | --- |
| #513、#532、#542、#558 | 等對應 PR 合併 | 分別對應 #530、#536、#543、#561（open） | PR 合併，或本機遇到 |
| #478、#555、#487、#486 | 監看 | Windows 視窗與 app 身分／最小化視窗的回報；#478 回報環境是 Windows 10，本機是 Windows 11；#555 與 #483 同一類；沒有已合併的修正 | 上游修復，或本機遇到 |
| #567、#569 | 監看 | Windows 無頭 UIA 動作啟動背景視窗（AutoSetFocus）、提權視窗快照空白卻回 `complete: true`；與本 fork 無頭使用最相關，無 PR | 上游修復，或本機遇到 |
| #479、#552 | 監看 | Word 內文未暴露、`launch calc` 逾時等滿；無 PR | 上游修復，或本機遇到 |
| #562 | 不適用 | EnumWindows 在 Codex sandbox 失敗；ADR-007 已記 `window_enum.rs` 的 `attach_input_desktop()`，fork 的 34 檔差異包含它 | Agent 子 shell 又出現 `EnumWindows failed` |
| #510、#537 | 等對應 PR 合併 | #510 對應 #515；#537 對應 #538；AGENTS.md 已規定分平台 cargo | PR 合併 |
| #512 | 不適用 | `scripts/jev` | 見 #517 |
| #491、#492、#494、#529、#533、#534、#548、#550、#554 | 不適用 | macOS／Linux 專屬或跨平台建議；#554（MCP stdio）已關閉 | 改發 macOS／Linux |

- **水位**：`reviewed_through` 設為 `2b0a7334`、`reviewed_release` 為 `v1.2.0`、`reviewed_pr_through` 為 569、`reviewed_issue_through` 為 577（檢查器列出的上限，不得更高，否則 release 之後開的項目被永久隱藏）。`monitored` 在 #456、#400 之外新增 #530、#543、#483、#561、#560 的 head（皆為 2026-11-10 唯讀 `gh pr view` 的值）；#456、#400 仍 open 且 head 未變。
- **移植 #522（open，head `a56aad93`，+1/-1）**：`scripts/check-architecture.sh` 在合併前後的 Windows 都 exit 1（`self-test: G11 did not fire for its planted case in crates/core/src/tree/mod.rs`；`docs/fork/WINDOWS-LIB-TESTS.md` 的「本機門禁範圍」已記同一訊息），`.githooks/pre-commit` 的 Architecture boundaries 因此拒絕提交。讀 #522：自測把 `@ABS@` 換成 Windows 路徑（反斜線）而 G11 以正斜線比對。先紅：改前 `bash scripts/check-architecture.sh` exit 1，輸出同上；後綠：套用 #522 的一行（`tmp` 改 `tmp.replace(os.sep, "/")`）後 exit 0，輸出 `architecture check passed`。這個檔屬上游持有但不在 `check_divergence.py` 的範圍（`crates`、`src`、`apps`、`npm`），所以登記在 `FORK.md` 第 2 節表中；上游合併 #522 後同步取上游版本。
- **合併後閘門**：`cargo fmt --all -- --check`、四套件 `clippy --all-targets -D warnings` 皆 exit 0；`cargo test -p agent-desktop-core --lib` 第一次跑有 1 筆失敗（`trace::trace_read::input_tests::concurrent_session_writers_share_the_remaining_event_budget`，parent 自己的 `emit` 回 `lock_timeout`，與此測試在合併前的檔案就存在）；單獨重跑 3 次各 exit 0、再跑整個 core lib 也 exit 0（1585 筆），判定為負載造成的鎖逾時，不是合併造成；`cargo test --no-fail-fast -p agent-desktop -p agent-desktop-ffi --tests` exit 0，其中只有 README 的 ABI major 一筆因合併失敗，已改文件。
- **pre-commit 的 lib 測試**：從 Git Bash 發起提交時，`.githooks/pre-commit` 的全套 `cargo test --lib` 三次都是 `1479 passed; 3 failed; 6 ignored`，失敗的 3 筆在 `system::launch::tests::live::`（`bare_name_never_chooses_planted_binary_in_current_directory` 的 `image path` panic，另兩筆是它持有 `NOTEPAD_LAUNCH_LOCK` 時 panic 造成的 `PoisonError`）。當時的觀察：`launch_app_impl` 成功回傳 pid，但 8 秒內沒有該 pid 的視窗（`window: None`），查 image path 時 pid 已結束；合併沒動 launch 程式或其測試；合併 commit 改從 PowerShell 發起、hook 完整執行後通過，沒有跳過 hook。**2026-11-12 根因追查（`f94dfa0d` 乾淨 worktree）**：(1) 該測試真正啟動的是作業系統自帶的 `C:\Windows\System32\notepad.exe`，還把測試替探針準備的參數（`--exact tree::fixture::… --ignored --nocapture`）交給它；測試其實不在測 Notepad，卻把「這個外部二進位啟動後存活並出現視窗」當前提。(2) 事故當天的 `notepad.exe` 是 10.0.26100.9278，Application 事件記錄在 2026-11-10 09:10 至 10:35 之間有 13 筆該檔的 APPCRASH（事件 1000，例外 `0xc0000005`，偏移 `0x8332`，版本與偏移完全一致），自 10-25 起的記錄裡沒有任何其他一筆。行程啟動後崩潰，正好對應「pid 已結束、沒有視窗」與連帶的 `PoisonError`。這是時間與簽名的對應，不是重現：9278 版只剩 WinSxS 內一份，從那裡啟動會在約 240 ms 內以代碼 0 結束，與 System32 內的行為不同，無法拿來重跑崩潰。(3) 該檔之後被服務更新（WinSxS 的 9818 於 11-10 19:38 暫存，現為 9949）。在 9949 上，乾淨 worktree 的 Git Bash 單跑該測試 20/20、live 群組完整並行 6 輪（其中 3 輪 24 核心滿載）、經 `scripts/cargo-test-isolated-home.sh` 全套 windows lib（exit 0）與一次真實 `git commit` 觸發的 pre-commit（`1482 passed; 0 failed; 6 ignored`）全數通過，PowerShell 同樣通過。所以「Git Bash 才失敗、PowerShell 才通過」的對照在現況重現不了，上文「環境最小化、cmd.exe 皆無法消除差異」的敘述只能讀作「崩潰是間歇的，它與發起 shell 的對應是巧合還是因果未能判定」，不能當根因。(4) 否證「Notepad 是 Store 轉接 stub」的假設：在 9949 上用產品 `agent-desktop launch notepad.exe --no-attach` 得到 pid 與視窗屬同一個行程（image 為 `System32\notepad.exe`）；只有經 ShellExecute 的啟動（PowerShell `Start-Process`）才會轉給封裝版 Notepad、原 pid 約 0.4 秒後結束，`CreateProcessW` 不會，所以產品的 `create_process` 沒有這個缺陷。(5) 同一個測試還有一個確定性的缺陷：只要維護者本機已開著任何 Notepad，`attach_if_running: false` 就會以 `ActionFailed: Application is already running` 拒絕啟動（修前 5/5 在 `launch_live_tests.rs:298` 失敗，與 shell 無關）。**修法**：該測試不再啟動 Notepad。bare name 的解析檢查（植入同名誘餌後解析結果仍是系統目錄）對 `notepad.exe` 與 `ping.exe` 都保留，因為解析不需要行程；實際啟動改用 `ping.exe -n 30 127.0.0.1`（無視窗、`timeout_ms: 0`），斷言被啟動行程的 image 是解析出的系統 `ping.exe` 而非植入檔。其餘 live 測試改用 `notepad_launch_lock()`，鎖被毒化時仍取得 guard，單一失敗不再連帶出 `PoisonError`。修後 Notepad 已開啟時該測試 3/3 通過，live 群組 9/9 通過。未改產品碼。
- **Windows lib 測試**：ROADMAP 記載的 8 筆失敗在乾淨 `c34b8b9f` 的 `cargo test -p agent-desktop-windows --lib`（HOME、USERPROFILE 指到暫存目錄、未設 `AGENT_DESKTOP_HOME`，BelowNormal）為 `1543 passed; 0 failed; 6 ignored`，沒有重現；與 `docs/fork/WINDOWS-LIB-TESTS.md` 的分類（多為並行負載逾時與桌面競態）一致，不代表那 8 筆已被消除。

## ADR-010: 修 main CI 兩處紅燈：codeql-action 釘點，與 apps/docs 的 minimatch 連同 glob 一起升（2026-11-10）

- **日期**：2026-11-10
- **狀態**：Accepted
- **觸發**：`Dependency freshness` workflow 失敗（`tools/check_dependency_freshness.py --strict` 報 `github/codeql-action/init`、`analyze` 宣告 4.38.2、最新 4.39.3）；Dependabot 告警 #5（`minimatch`，medium，`apps/docs/pnpm-lock.yaml`，受影響 `>= 7.0.0, < 11.0.1`，修補版 11.0.1），Dependabot 自動更新失敗（run 42744296217）。
- **決策一：repin codeql-action 到 v4.39.3**。`gh api repos/github/codeql-action/git/ref/tags/v4.39.3` 回 annotated tag（`f3bbb056`），再解 `git/tags/f3bbb056` 得 commit `33d7b85da1a04171e211befe2c739303b9a4c066`。`.github/workflows/codeql.yml` 的 init、analyze 共 4 行改到此 SHA，註解 `# v4.39.3`。原 ADR-006 第 3 點的 `dependency-deferrals.json` 兩筆 codeql 延後（4.39.1）因此失去對象，已刪除。這 4 行不再與 upstream/main 相同；上游 workflow 檔下次同步若衝突，取較新的 SHA。
- **決策二：apps/docs 的 minimatch 告警（GHSA-g3hv-75wg-m249，Dependabot #5）修，方法是 minimatch 與 glob 一起升**（取代同日稍早的「不修、登記延後」）。`apps/docs` 是上游帶進來的文件站，fork 不發佈，CI 不建置它；minimatch 是間接依賴（`@ts-morph/common@0.28.1` 與 `glob@11.1.0`，後者由 `@vercel/geistdocs@2.14.0` 使用），唯一修補版是 11.0.1 起。
  - **第一次嘗試（commit `5cd2c10e`，已由 `c1d86932` 撤回）**：只用 pnpm override 把 minimatch 升到 11.0.1。審查實測發現 `glob@11.1.0` 用 `instanceof RegExp` 判斷比對元素，minimatch 11 改成 Matcher 物件後，`**/*.md`、`**/*` 等萬用字元一律靜默回 `[]`，CI 不建置 apps/docs，不會變紅。所以只升 minimatch 不可行。
  - **為什麼先前結論「沒有升級路徑」不完整**（2026-11-10 `npm view`）：`@vercel/geistdocs` 最新 2.14.4 仍宣告 `glob ^11.0.0`、`@ts-morph/common` 最新 0.29.0 仍宣告 `minimatch ^10.0.1`，這兩點屬實；但 glob 自己早已有宣告 minimatch 11 的版本：`glob@14.0.0` 起 `minimatch ^11.0.0`，`14.0.4`（2026-11-06）宣告 `minimatch ^11.0.5`、`path-scurry ^3.0.0`、`minipass ^7.1.3`。所以不用等 geistdocs，用 override 讓 geistdocs 底下的 glob 換成 14.0.4 即可。
  - **相容性評估（讀 `@vercel/geistdocs@2.14.0` 發佈包 `dist/cli/index.js`）**：geistdocs 只在兩處呼叫 glob，都是 `import { glob } from "glob"` 的非同步函式：`translate` 的 `glob(pattern, { cwd, absolute: true, nodir: true })`（預設樣式 `content/docs/**/*.mdx`），與 `update` 的 `glob(patterns, { cwd, nodir: true, dot: true, ignore: [".git/**", ...] })`（預設 `**/*`）。這四個選項在 glob 14 的 README 仍在。11 到 14 的破壞性變更：glob CLI 搬到 `glob-bin`（13 起；geistdocs 不用 bin）、engines 由 `20 || >=22` 放寬為 `18 || 20 || >=22`（本 repo node v26 符合）。**更正**：先前寫的「`geistdocs search sync` 會產出空索引」機制有誤，`search sync` 讀的是 Next 建置後 `.next` 的預渲染輸出（`prerender-manifest.json` 與 `export.body`），不經 glob；受影響的是 `translate`、`update` 兩個指令（找不到檔案）。geistdocs 其餘地方不用 glob；`ts-morph` 在 geistdocs 只以記憶體檔案系統 `createSourceFile` 解析 `geistdocs.tsx`，沒有走 `@ts-morph/common` 的 `matchGlobs`。
  - **修法**：`apps/docs/pnpm-workspace.yaml` 的 `overrides` 加 `"@vercel/geistdocs>glob": 14.0.4` 與 `minimatch: 11.0.5`（11.0.5 於 2026-11-05 發佈，`minimumReleaseAge: 2880` 即兩天，pnpm 解析通過）。`@ts-morph/common@0.28.1` 宣告的是 `minimatch ^10.0.1`，override 是硬把它換到 11；它只在 `NodeRuntime.getPathMatchesPattern` 與 `BrowserRuntime.getPathMatchesPattern` 呼叫 `minimatch.minimatch(path, pattern)`。lockfile 用 pnpm 11.1.3 `--lockfile-only` 重產，diff 只有：移除 `glob@11.1.0`、`minimatch@10.2.6`、`path-scurry@2.0.2` 與僅由 glob 11 帶入的 `foreground-child`、`jackspeak`、`@isaacs/cliui`、`package-json-from-dist`、`signal-exit`；新增 `glob@14.0.4`、`minimatch@11.0.5`、`path-scurry@3.0.0`、`@isaacs/nonrecursive-glob-match@1.1.0`（minimatch 11.0.5 的新依賴）。lockfile 中 minimatch 只剩 11.0.5，`pnpm why minimatch glob` 顯示 glob 只有一份 14.0.4（僅 geistdocs 使用），沒有其他 glob 消費者。
  - **驗證（在空的暫存 HOME/USERPROFILE 下，升級前後兩棵樹各自 `pnpm install --frozen-lockfile --ignore-scripts`，逐項比對）**：(a) 用 geistdocs 實際的兩種呼叫形狀對真實的 `apps/docs`（38 個 mdx）跑 11 個樣式（`content/docs/**/*.mdx`、`**/*.{md,mdx}`、`**/*`＋`ignore`＋`dot`、`{a,b}`、`[a-c]`、`@(…)` 等），升級前後結果逐項完全相同，其中 5 項與不經 glob 的 fs 走訪基準逐項一致，其餘幾項的差異只是沒設 `nodir` 時多回傳名稱像 `sitemap.md`、`llms.mdx` 的路由目錄；合成樹重現腳本在 glob 14＋minimatch 11.0.5 下的 `**/*.md`、`**/*.{md,mdx}`、`**/*`、ignore 皆非空且與舊版一致（`Minimatch.set` 元素型別為 `Matcher`，證明確實跑在 minimatch 11 的資料結構上）。(b) `minimatch(path, pattern)` 對 26 個路徑 × 43 個樣式（絕對路徑、Windows 磁碟機路徑、`!(…)`、`{1..3}`、dot 目錄、`node_modules`）共 1118 組，10.2.6 與 11.0.5 零差異。(c) 兩棵樹 `fumadocs-mdx` 與 `next build` 皆 exit 0、輸出相同，預渲染檔案清單各 657 個且名稱雜湊相同，`/desktop/api/search/export` 的 `export.body` 位元組相同（38 份文件）。(d) 真的跑 `geistdocs translate`（無參數與不存在的樣式），升級前後都回報 `Found 38 MDX file(s)` 與 `No MDX files found matching pattern`。
  - **驗證的限制**：`geistdocs search sync` 在升級前後的樹上都停在 `/api/search/export was not statically generated by the latest Next.js build.`（CLI 寫死該路徑，而本站的路由在 microfrontends 前綴下是 `/desktop/api/search/export`），與本次變更無關，所以沒能驗證上傳那一段；它不經 glob，上述 `export.body` 相同已涵蓋其輸入。`translate` 驗證時 CLI 越過檔案搜尋後開始翻譯，向 CLI 預設的翻譯服務發了請求（內容是上游公開文件的 mdx，只發生在暫存副本）。Dependabot 告警是否在 push 後自動關閉尚未驗證。
  - **登記方式**：這兩條 override 登記在 `docs/DIVERGENCE.md`。`.github/dependency-deferrals.json` 只處理 `check_dependency_freshness.py` 讀的宣告（Cargo、Actions），不讀 apps/docs，所以不放進去。**不在 GitHub 上 dismiss 告警**，那由維護者決定。
  - **移除條件**：`@vercel/geistdocs` 自行依賴 glob >= 14（或相容 minimatch 11 的 glob）且 `@ts-morph/common` 宣告 minimatch >= 11.0.1 後，兩條 override 都可刪；兩者缺一不可單獨留 `minimatch` override，否則重現 `5cd2c10e` 的靜默空結果。

## ADR-011: 獨立覆核 v1.2.0 後的加固：MCP 預設關閉危險工具、launch 拒絕 UNC、暫定落點型別化（2026-11-11）

- **日期**：2026-11-11
- **狀態**：Accepted
- **觸發**：獨立覆核（ocx-gpt-6-luna，唯讀靜態讀碼）對合併進來的上游 v1.2.0 提出 7 項；每項先由本 fork 自行讀碼確認再修。
- **F1（高，上游 #519 引入）**：MCP 把所有葉指令公開成工具，`press`、`key-down`、`key-up` 的 `--force` 出現在 schema，可繞過 Windows 危險組合封鎖（`win+r` 等）而執行任意指令；`launch`、`batch`、會寫任意路徑的 `screenshot PATH`、`trace export --out`、`clipboard-get --out`、`session gc` 也都可達。決定：MCP 沒有既有使用者，所以直接改預設。`launch`、`batch`、檔案輸出（連同 `session gc`）、DevTools 與 inspector 參數預設關閉，分別以 `agent-desktop mcp --allow-launch`、`--allow-batch`、`--allow-file-write`、`--allow-cdp` 開啟；`force` 與 `launch cwd` 永遠不提供。檔案路徑限制在 `<session 目錄>/mcp-output`（不是整個 session 目錄，否則可覆寫 manifest 與 trace），開啟時必須有 `--session` 或 `AGENT_DESKTOP_SESSION`。限制分兩層：目錄過濾 schema，另外伺服器把限制放進子行程環境變數，子行程在 `command_policy::preflight` 對已解析的 `Commands` 強制，所以 batch 項目（同一個 preflight）無法繞過；只過濾 JSON 會漏掉 batch 內的 `force`。文件寫明 MCP client 等同使用者，不是沙盒。
- **F2（中，既有）**：`launch_path.rs` 接受 UNC，`resolve_executable` 的 `is_file` 對 `\\server\...` 發 SMB（NetNTLM 洩漏）並可執行遠端 exe。決定：所有模式（CLI 與 MCP）拒絕 UNC、`\\?\UNC\`、`\\.\` 裝置路徑與正斜線寫法，延伸前綴 `\\?\` 與 NT 前綴 `\??\` 後面只接受 `X:\` 絕對磁碟路徑；`\??\UNC\`、`\??\GLOBALROOT\`、其他裝置名稱及其正斜線寫法一律拒絕，在碰檔案系統之前回 `INVALID_ARGS`；`launch --cwd` 也套同一規則。
- **CLI 檔案路徑**：Windows 的 `screenshot PATH`、`clipboard-get --out`、`clipboard-set --image`／`--file-url`、`cursor-overlay enable --image`／`--pointer-image`、`trace export --out`、全域 `--trace` 與 `--debug --screenshot` 與 launch 共用 core 的詞法檢查，在檔案系統存取前拒絕 UNC 與裝置命名空間（含正斜線與混合分隔符）。NT 前綴 `\??\`（含 `/??/` 寫法）後面只接受 `X:\` 絕對磁碟路徑，拒絕 UNC、GLOBALROOT 與其他裝置名稱。保留相對路徑、本機磁碟、延伸磁碟與 NT 絕對磁碟路徑；batch 項目經相同的 command preflight 檢查。此檢查只拒絕明示的遠端路徑，不解析本機連結或映射磁碟的目的地。
- **F3（中低，既有）**：`launch --cwd` 任意目錄可致 DLL 劫持。決定：MCP 移除 `cwd`；CLI 保留，文件警示只傳可信目錄。
- **F4（低）**：`--arg=--remote-debugging-port=...` 可繞過 `--cdp`。決定：沒有 `--allow-cdp` 時，`--cdp` 與以 `remote-debugging`、`remote-allow-origins`、`inspect` 開頭的 `--arg`（忽略大小寫，`-`、`--`、`/` 前綴皆算）一律拒絕，batch 項目同樣適用。
- **F5（低，上游 #442）**：`resolve_errors.rs` 與 `resolve_saved_ref.rs` 的錯誤建議引導 agent 改用 `--headed` 座標點擊挑選相同控制項，等於按位置猜。決定：改為「重新 snapshot 挑唯一控制項，或請人確認」，skills 與文件同步。
- **F6（低）**：`land_saved_ref` 的暫定 handle 只靠呼叫端自律不拿去 dispatch。決定：新增 `ProvisionalHandle`（無 Deref、無轉換，唯一出口 `for_reads`），`land_within_deadline` 回 `ResolveAttemptOutcome<ProvisionalHandle>`。dispatch 拿的是完整 `resolve_saved_ref` 的 `NativeHandle`，編譯器擋下把暫定 handle 放進 dispatch 位置。限度：`for_reads` 回 `&NativeHandle`，且公開的 `execute_verified_action` 簽章（FFI 也用）未改，所以保證是「不經明確的 `for_reads` 就過不了編譯」，不是不可偽造。
- **F7（低）**：`recorded_window` 在 `source_window_id` 缺席時取同 pid 第一個視窗。決定：同 pid 且同 generation 的候選多於一個就回 `AMBIGUOUS_TARGET`（`details.kind: saved_ref_window_ambiguous`）；函式因 `resolve_saved_ref.rs` 已 399 行而拆到 `recorded_window.rs`。
- **`close-app --force`**：MCP 的移除方式見下方修正；CLI 檔案路徑限制見上方「CLI 檔案路徑」。
- **推送前審查後的修正（2026-11-12，取代上文與之衝突的敘述）**：
  - **`--allow-cdp` 不是獨立的硬邊界**。上文 F4 只看 `--arg` 前綴，審查指出三個繞法：`--env NODE_OPTIONS=--inspect=...` 或 `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS=--remote-debugging-port=...`、`ELECTRON_*`，以及把開關嵌在單一參數裡（`/c start msedge --remote-debugging-port=9222`）。現在沒有 `--allow-cdp` 時，拒絕這三個環境變數（不分大小寫），並對所有 `--arg` 與 `--env` 做不分大小寫的子字串掃描（`remote-debugging`、`remote-allow-origins`、`inspect`、`marionette`）。這仍只是防意外與直接請求：`--allow-launch` 開啟時 client 可以啟動 `cmd` 或 `powershell` 再組出開關，文字掃描追不到，所以真正的決定是 `--allow-launch`，文件已照實寫。掃描會誤擋含 `inspect` 的正常參數（例如檔名 `inspect.txt`），取捨是寧可多擋。
  - **MCP `launch --env` 拒絕 `PATH`、`PATHEXT`、`COMSPEC`**（所有 opt-in 下都拒絕），與拒絕 `cwd` 同理：它們決定新程序先找到哪個程式或 DLL。
  - **`is_inside` 不再在解析失敗時放行**。輸出目錄不存在、或最深的既有祖先解析失敗，一律拒絕；伺服器在啟動時建立 `mcp-output`，讓子行程能解析它。詞法上再拒絕 Windows 保留裝置名（`CON`、`PRN`、`AUX`、`NUL`、`CONIN$`、`CONOUT$`、`COM0-9`、`LPT0-9` 含上標，不分大小寫、含副檔名如 `NUL.png`）、以 `.` 或空白結尾的部件、`:`（交替資料流）與萬用字元。
  - **`close-app --force` 也從 MCP 移除**（上文「force 不提供」原本過度宣稱：`close-app --force` 終止程序，仍公開）。批次項目同樣被擋。
  - **`session gc` 拆成獨立的 `--allow-session-gc`**。它刪除狀態目錄下已結束或過期的 session，範圍不限於 `mcp-output`，不該跟檔案輸出綁在一起。
  - **F6 的敘述修正**：原文「dispatch 被交付完整 resolve_saved_ref 的 handle，所以編譯器擋下」不精確。型別保證的只是「暫定 handle 不經明確的 `for_reads()` 就不能當 `NativeHandle` 用」；`for_reads()` 的結果仍可傳進 dispatch，防止它的是 `dispatch_resolved_landing` 的 handle 來自完整的 `resolve_saved_ref`，且 `ref_action` 內沒有任何路徑把 `for_reads()` 接到 `execute_verified_action`。`ProvisionalHandle` 現為公開型別，文件附一個通過的範例與兩個 `compile_fail` 範例（無 `Deref`、無 `From`），釘住型別層的部分。
  - **技能文件**：`commands-interaction.md` 的選擇表原本仍把 `--headed mouse-click --xy` 當 click 的後備，改成排除 twin 與 `AMBIGUOUS_TARGET`。
- **第二輪複審的修正（2026-11-12）**：
  - debug 標記補 `jdwp`、`agentlib`、`xrunjdwp`、`debug-port`、`debug-brk`；inspector 類環境變數補 `JAVA_TOOL_OPTIONS`、`_JAVA_OPTIONS`、`JDK_JAVA_OPTIONS`。
  - MCP 限制下 `launch --env` 的變數名稱含任何非 ASCII 字元就直接拒絕（Windows 對非 ASCII 字母做大小寫折疊，例如不帶點的 ı 對應 `I`，`NODE_OPTıONS` 會繞過 ASCII 比對）；值不受限制。
  - 保留裝置名：`COM`／`LPT` 後接任何一位以上的數字（含多位數與上標）都拒絕；原本只認單一位數。
  - 程式搜尋與注入類環境變數擴充到 `PSMODULEPATH`、`PYTHONPATH`、`PYTHONSTARTUP`、`NODE_PATH`、`CLASSPATH`、`DOTNET_STARTUP_HOOKS`、`DOTNET_ADDITIONAL_DEPS`、`PERL5LIB`、`RUBYLIB`，與 `PATH` 同類、所有 opt-in 下都拒絕。
  - 重申：`--allow-launch` 才是真正的信任決定，這些清單與標記都是縱深防禦；開啟後 client 可以啟動 `cmd`、`powershell` 或直譯器，自己設定任何變數。
- **第三次覆核的修正（2026-11-12，實證）**：
  - **覆核指出的檢查缺陷為真，但目前不是可直接利用的越界寫入**。`is_inside` 找最近既有祖先時用 `Path::exists()`，它跟隨連結，懸空連結（目標不存在）回 false，於是被跳過、把輸出目錄當祖先放行。實證：在輸出目錄內以 `mklink /J` 建 junction、刪掉目標使其懸空，`is_inside(<out>\link\stolen.png)` 回 true（修前測試紅，`a_dangling_junction_under_the_output_directory_is_refused`）。
  - **後段擋下的那一步**：寫入路徑為 `write_user_atomic`，先 `ensure_user` 建父目錄，Windows 上是 `create_dir_all(<out>\link)`；對懸空 junction 它回 `AlreadyExists`（Win32 183）而失敗，檔案不會寫出。檔案層的懸空 symlink 則由 `validate_user_destination` 以 `symlink_metadata` 拒絕。兩者都是既有行為，不是本函式保證的；本次修正讓檢查本身不再依賴它們。
  - **修法**：`is_inside` 增加 `no_link_below`，逐層以 `symlink_metadata`（不跟隨）走過 root 之下每個部件，最終檔名也在內；任何 symlink 或 Windows reparse point（含懸空，`FILE_ATTRIBUTE_REPARSE_POINT`）即拒絕；第一個不存在的部件結束走訪。解析祖先改用 `symlink_metadata` 找，與走訪一致。測試：`a_dangling_junction_under_the_output_directory_is_refused`、`a_junction_named_as_the_output_file_is_refused_whether_or_not_it_resolves`（修前後各跑一次，紅→綠）。
  - **未實測**：懸空的檔案 symlink。此環境建立 symlink 需系統管理員權限，只靠讀碼推論。
  - **殘餘風險（TOCTOU）**：檢查通過到 `ensure_user` 之間仍有時序窗口，若有程序在輸出目錄內把某部件換成連結，寫入會跟隨。Windows 上要消除它需要 reparse-aware 的建檔與 final path 驗證，會動上游核心寫入路徑，本次不做。能在輸出目錄內放連結的只有 `--allow-launch` 開啟後的 client（可啟動 `cmd`），或同一使用者的其他程序；後者本來就能寫任意位置，前者已等同使用者，所以這個窗口不是 MCP 預設設定下的新增攻擊面。
  - **取捨（拒絕方向）**：輸出目錄之下的 reparse point 一律拒絕，包括雲端佔位檔與去重檔。預設輸出位置不在 OneDrive，代價只是誤擋罕見的合法路徑，不會放行任何越界路徑。
  - **測試釘住點**：`a_live_junction_back_into_the_output_directory_is_refused_too` 只靠 `no_link_below` 擋下（拿掉它即紅）；懸空的兩個測試在祖先判定那道也會被擋，所以不獨佔這條性質。
- **第四次覆核的修正（2026-11-12，唯讀覆核，實測 parser 與檢查函式）**：
  - **程式載入類環境變數不在永久封鎖清單**。覆核以 `launch --env` 實測，下列變數原先在 opt-in 全開時仍被接受：.NET 與 CoreCLR profiler 設定（`COR_*`、`CORECLR_*`、`DOTNET_*` 中含 `PROFIL` 者，含 `_32`、`_64` 後綴），它們讓程序把指定的原生 DLL 載入進來；`RUBYOPT`、`PERL5OPT`（預載模組）；`PYTHONHOME`、`PYTHONUSERBASE`、`NODE_REPL_EXTERNAL_MODULE`；`BASH_ENV`；Git 會執行的 helper（`GIT_SSH`、`GIT_SSH_COMMAND`、`GIT_EXEC_PATH`、`GIT_ASKPASS`、`GIT_EDITOR`、`GIT_PAGER`、`GIT_PROXY_COMMAND`、`GIT_EXTERNAL_DIFF`）與 `SSH_ASKPASS`；以及 Git 設定注入 `GIT_CONFIG_*`（可設 `core.sshCommand`）。修法：併入 `CODE_LOADING_ENV_KEYS`、`GIT_CONFIG_` 前綴與 profiler 前綴規則（不分大小寫），所有 opt-in 下都拒絕，batch 項目同樣。函式由 `is_program_search_env_key` 改名為 `is_code_loading_env_key`。
  - **Firefox 的 `--start-debugger-server` 未在 debug 標記內**。覆核以單參數 `--start-debugger-server 9222` 與無 `--allow-cdp` 實測通過。修法：標記補 `start-debugger-server`；測試涵蓋單／雙連字號、大小寫、等號、分離 port、shell 字串。
  - **載入與端點分開處理**：見下方載入規則；`DOTNET_DiagnosticPorts` 未列入永久封鎖清單，因為它開的是診斷端點，不是載入。
  - **測試（先紅後綠）**：`code_loading_variables_are_refused_even_with_every_opt_in`、`firefox_debugger_server_switch_needs_the_cdp_opt_in_in_every_spelling`，修前在 `mcp::confinement::tests` 共 2 項紅、其餘 12 項綠；修後 `cargo test -p agent-desktop --bin agent-desktop mcp::` 共 57 項全綠。`ordinary_variables_that_only_look_similar_are_still_allowed` 釘住誤擋的邊界（如 `DOTNET_TieredPGO`、`GIT_TRACE`）。
  - **未驗證**：未啟動 .NET、Ruby、Perl、Python、Git 或 Firefox 等真實程序，未確認 DLL 或模組實際載入，也未確認 Firefox 接受該參數的版本條件。這些都是「檢查函式接受或拒絕」的證據，不是攻擊成功或失敗的證據。
  - **信任邊界不變**：`--allow-launch` 開啟後，client 仍可啟動 `cmd`、`powershell` 或直譯器自行設定任何變數；本節清單是縱深防禦，文件與 README 照實寫明。
- **載入規則（2026-11-14）**：先拒絕載入參數與改變執行目標的環境變數，再套用 `--allow-cdp`。此旗標只放行偵錯端點，不放行載入。
  - `--require`、`--import`、`--loader`、`--experimental-loader` 的等號或分離值寫法，以及 `-r module`，在 `--arg` 與環境變數值中一律拒絕，包括 `NODE_OPTIONS`；文字讀兩次：一次以空白與引號切開，一次照 Node 讀 `NODE_OPTIONS` 的方式去掉引號與反斜線再以空白切開，所以 `--re""quire=./m.js`、`"--req\uire" ./m.js`、`-""r ./m.js` 這類把引號或跳脫字元夾進名稱的寫法也會被拒（Node v26 實測三者都會載入）。雙破折號名稱不分大小寫並把 `_` 視同 `-`（Node 本身就這樣處理，`--experimental_loader` 實測會載入）；不分大小寫是額外的保守，Node 並不接受 `--REQUIRE`。`-r` 照 Node 區分大小寫，`-R` 不算載入（`LESS=-R`、`grep -R` 可用）；代價是獨立的小寫 `-r` 不分程式一律拒絕，例如 VS Code 的 `code -r`，README 中英已寫明。[Node.js CLI](https://nodejs.org/api/cli.html#-r---require-module) 定義 `-r` 為預載模組；[Node.js 參數解析器](https://github.com/nodejs/node/blob/main/src/node_options-inl.h) 只對雙破折號選項拆等號，短選項以完整名稱查表，因此 `-rmodule` 與 `-r=module` 不會載入，不列入載入規則。`-remote-debugging-port`、`-remote-allow-origins` 等 Chromium 單破折號開關也不算載入，仍受 cdp 規則限制；`--requirement`、`--import-map` 不算載入參數。這是文字檢查，不是完整 shell parser。
  - `--openssl-config`（含底線寫法）在 `NODE_OPTIONS` 中可透過設定檔載入 OpenSSL engine，同列載入參數，一律拒絕；效果相同的環境變數 `OPENSSL_CONF`，以及選擇 engine 與 provider 目錄的 `OPENSSL_ENGINES`、`OPENSSL_MODULES`，併入永久封鎖清單（Node v26 實測 `OPENSSL_CONF` 與 `--openssl-config` 都會嘗試載入設定檔指定的 DLL）。
  - 偵錯端點標記也照 Node 把 `_` 視同 `-`，所以 `--debug_port=9229`、`--remote_debugging_port=9222` 同樣要 `--allow-cdp`。只對以 `-` 開頭的選項形狀片段這樣讀（環境變數先去掉 `KEY=`），`APP_DEBUG_PORT=1` 這類變數名稱不受影響。
  - **測試（先紅後綠）**：`underscore_spellings_of_loader_options_are_refused_like_dashes`、`quotes_and_escapes_spliced_into_node_options_are_refused`、`uppercase_short_r_is_not_module_loading_because_node_options_are_case_sensitive`、`openssl_config_is_refused_because_it_loads_engines`、`underscore_spellings_of_debug_options_need_the_cdp_opt_in`，修前 5 項紅；`node_options_may_hold_only_inspector_endpoint_options`、`snapshot_blob_in_arguments_is_refused_because_it_runs_its_own_main` 修前紅；三項舊測試原本預期 cdp 下 `NODE_OPTIONS` 可放任意選項，改為新政策的預期。修後 `cargo test -p agent-desktop --bin agent-desktop` 290 項全綠，`cargo clippy --all-targets -D warnings` 通過。
  - Electron 鍵名不分大小寫並忽略前後空白。依 [Electron 環境變數文件](https://www.electronjs.org/docs/latest/api/environment-variables) 分別決定：`ELECTRON_RUN_AS_NODE` 改用 Node 執行模式；`ELECTRON_NO_ASAR` 改變模組解析方式；`ELECTRON_OVERRIDE_DIST_PATH` 指定另一份執行檔；`ELECTRON_TRASH` 在 Linux 的 [GetTrashCommandPrefix](https://github.com/electron/electron/blob/main/shell/common/platform_util_linux.cc) 選擇 `gio`、`kioclient`、`kioclient5`、`trash-put` 或 `gvfs-trash`，會改變執行的輔助程式，故保留封鎖。它只接受固定選項，不是任意程式路徑。這四個鍵無論值為空、`0` 或其他值，所有 opt-in 下都拒絕。`ELECTRON_INSTALL_PLATFORM` 與 `ELECTRON_INSTALL_ARCH` 只決定安裝期下載的平台與架構，不選擇啟動時載入的程式，因此刻意不列入永久封鎖清單，保留既有 `ELECTRON_*` 的 cdp 規則。
  - `ELECTRON_ENABLE_LOGGING`、`ELECTRON_LOG_FILE`、`ELECTRON_LOG_ASAR_READS` 控制紀錄；`ELECTRON_ENABLE_STACK_DUMPING`、`ELECTRON_DEFAULT_ERROR_MODE` 控制當機診斷；`ELECTRON_DEBUG_NOTIFICATIONS`、`ELECTRON_DEBUG_MSIX_UPDATER`、`ELECTRON_DEBUG_DRAGGABLE_REGIONS` 控制診斷輸出；`ELECTRON_NO_ATTACH_CONSOLE` 控制主控台連接；`ELECTRON_FORCE_WINDOW_MENU_BAR` 控制選單。它們本身不指定載入程式或執行目標，保留既有 `ELECTRON_*` 的 cdp 規則；其他未分類的同前綴鍵也不擴大權限。這不代表允許任意日誌路徑是獨立安全邊界。
  - `NODE_OPTIONS` 改用白名單：只准 `--inspect`、`--inspect-brk`、`--inspect-port`、`--inspect-wait`、`--debug-port`（同樣去引號、`_` 視同 `-`），未開啟 cdp 時拒絕，開啟時可用；其他任何選項，含 `--max-old-space-size` 這類無害的，一律拒絕。理由：Node 持續新增會載入或執行程式碼的選項，黑名單一定落後。覆核在 Node v26 實測 `NODE_OPTIONS=--snapshot-blob ./snap.blob` 會以快照裡的 main 取代原本的腳本，黑名單版當時漏掉；`--snapshot-blob` 另列入一般參數的載入清單。batch 項目套用相同檢查。
  - **已知限制**：參數與環境變數值仍用黑名單，所以 `node --env-file=…`、`node --experimental-config-file=…` 這類直接給 `node` 的參數沒有攔；它們等同直接啟動 `node` 執行任意腳本，屬於 `--allow-launch` 本來就不是邊界的範圍。
  - **其他偵錯變數也改白名單（2026-11-14 同日）**：`WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS` 原本在 cdp 下整串放行，可以帶 `--renderer-cmd-prefix`、`--gpu-launcher`、`--browser-subprocess-path` 這類會啟動其他程式的 Chromium 開關；現在只准 `--remote-debugging-port`、`--remote-allow-origins`（去引號、名稱不分大小寫）。`JAVA_TOOL_OPTIONS`、`_JAVA_OPTIONS`、`JDK_JAVA_OPTIONS` 原本可帶 `-agentpath:`、`-agentlib:<任意>`、`-javaagent:`、`-XX:OnOutOfMemoryError=` 與 `@argfile`；現在每個片段都必須是 `-agentlib:jdwp=…`，且子選項逐一用白名單檢查：只准 `transport`、`server`、`address`、`suspend`、`timeout`、`quiet`、`includevirtualthreads`，`transport` 只准內建的 `dt_socket`、`dt_shmem`。理由：JDWP 會把 `transport=` 的值當成 DLL 名稱載入（找不到內建的就照 Windows DLL 搜尋，含絕對路徑與 UNC），`launch=` 會在初始化時執行指定程式，`logfile=` 會寫到任意路徑；`onthrow`、`onuncaught`、`onjcmd` 與未知子選項一律拒絕。舊式 `-Xrunjdwp:` 也拒絕。OpenJ9 的 `IBM_JAVA_OPTIONS`、`OPENJ9_JAVA_OPTIONS` 一併列入偵錯變數並套用同一份 Java 白名單；`WEBVIEW2_BROWSER_EXECUTABLE_FOLDER`（選 WebView2 執行檔）與 `JAVA_HOME`（啟動器據此找 `java.exe`）併入永久封鎖清單。殘餘：裁剪過、沒有 `jdk.jdwp.agent` 的 runtime 會以系統 DLL 搜尋找 `jdwp.dll`，但決定搜尋順序的 `PATH` 與工作目錄 MCP 都不能設定，視為縱深防禦可接受。代價是 `-Xmx1g`、`--disable-gpu` 這類無害設定也無法經 MCP 帶入。測試 `webview2_arguments_may_hold_only_remote_debugging_switches`、`java_option_variables_may_hold_only_a_jdwp_agent_that_launches_nothing` 修前紅；`confinement_tests.rs` 裡三筆原本預期 cdp 下可放 `--x`、`-Xmx1g` 的案例改成端點值。覆核又補 `jdwp_suboptions_that_load_libraries_or_write_files_are_refused`、`openj9_option_variables_follow_the_java_allow_list`、`runtime_location_variables_are_refused_even_with_every_opt_in`，修前紅。另外 `-javaagent:`、`-agentpath:` 併入參數與所有環境變數值的載入檢查（`JAVA_OPTS`、`MAVEN_OPTS` 這類只由包裝腳本讀的變數因此也擋得到；測試 `java_agent_options_in_any_argument_or_variable_are_refused`）。白名單的值檢查拆到 `src/mcp/confinement_endpoint_env.rs`，守每檔 400 行上限。JDWP `address=*:5005` 會監聽所有介面、`server=n` 會主動連出，與 `NODE_OPTIONS` 的 `--inspect=0.0.0.0` 同屬 cdp 已接受的端點暴露。修後 `cargo test -p agent-desktop --bin agent-desktop` 296 項全綠。

## ADR-012: Windows lib 測試逾時裕度的完成條件（2026-11-16）

主人授權小瑪裁決。完成條件以安靜桌面全量並行連跑 3 次皆綠為準；24 忙迴圈壓力下的結果只記錄、不作門檻。截圖類測試的產品預算維持不變，不為壓力測試放寬。殼層 UIA 類先做對照實驗，確認放寬測試傳入的期限是否足夠，不足則歸產品端。重新考慮條件：安靜桌面也持續出現 `UIA_E_TIMEOUT`。

## ADR-013: Supply Chain 的 chrono 告警用升 lock 解，並重整依賴擱置（2026-11-21）

- **日期**：2026-11-21
- **狀態**：Accepted
- **觸發**：`Supply Chain` 自 2026-11-18 起每次 push 都失敗（例：run 44870444398），`cargo deny` 報 `RUSTSEC-2026-0543`：chrono 無人維護、所有版本受影響、沒有可升的安全版。同日 `python tools/check_dependency_freshness.py --strict` exit 1：`zbus` 最新 6.5.0 超過 deferral 的 6.2.1，`github/codeql-action` 4.39.4 沒有 deferral。
- **chrono 從哪裡來**：`cargo tree -i chrono` 只有一條路：`chrono 0.4.45` ← `uiautomation 0.25.0` ← `agent-desktop-windows`。`uiautomation` 0.25.0 的 `src/core.rs` 只用 `chrono::Local::now().timestamp_millis()` 算 matcher 的逾時。本 repo 自己的程式沒有用 chrono。
- **上游怎麼處理**：上游 `c465134e`（#714，2026-11-17）在 `deny.toml` 加一筆 `RUSTSEC-2026-0543` 例外，理由是當時最新的 `uiautomation 0.25.1` 仍需要 chrono，並寫明「uiautomation 拿掉 chrono 時移除」。這個 commit 不在 `v1.3.1` 內，上游 `main` `e8934a5e` 的 `Cargo.lock` 仍是 `uiautomation 0.25.0`。
- **決策一：升 `Cargo.lock`，不加例外**。crates.io 的依賴清單顯示 `uiautomation 0.25.2`（2026-11-20）起不再依賴 chrono，0.25.3（2026-11-21）同樣沒有；上游例外寫的移除條件已經成立。`crates/windows/Cargo.toml` 宣告的是 `uiautomation = "0.25"`，所以只動 lock：`uiautomation` 0.25.0 → 0.25.3、`uiautomation_derive` 0.7.8 → 0.7.11、`syn` 3.0.3 → 3.0.10（derive 0.7.10 起要求 `^3.0.10`）、`proc-macro2` 1.0.106 → 1.0.107、`quote` 1.0.45 → 1.0.47；lock 移除 chrono 與只由它帶入的 `iana-time-zone`、`iana-time-zone-haiku`、`android_system_properties`、`num-traits`、`cc`、`find-msvc-tools`、`shlex`。`Cargo.toml` 與 `deny.toml` 都沒改。「無人維護」不是漏洞，例外本身站得住；選升級是因為乾淨的修法存在，而且少一筆要記得回頭刪的例外。
- **新版剛發佈，所以讀過差異**：0.25.2 與 0.25.3 分別只發佈一天與當天。把 0.25.0 與 0.25.3 的 `src`（以及 derive 0.7.8 與 0.7.11）各自用同一版 rustfmt 正規化後比對，實質差異約 460 行（derive 16 行），逐行讀過：`Into` 實作改寫成 `From`、巢狀 `if let` 改成 let-chain、`transmute` 換成直接轉型、`Ok(unsafe { … })` 拆成兩行、`&Vec<T>` 參數改 `&[T]`、matcher 逾時由 `chrono::Local` 改成 `std::time::Instant`、`VT_ERROR` 與 `VT_HRESULT` 的分支合併。沒有新增網路、檔案或啟動程序的程式碼，兩個 crate 都沒有 `build.rs`。`uiautomation_derive` 是 proc macro，在建置期執行，同樣讀過。沒有做的事：沒有比對 crates.io 上的原始碼與該專案 Git 倉庫的 tag 是否一致，也沒有讀 `syn`、`proc-macro2`、`quote` 的差異。
- **決策二：`codeql-action` 重釘 v4.39.4**，沿用 ADR-010 決策一的做法（那四行本來就與上游不同，再加 deferral 只會在下一版又失效）。`gh api repos/github/codeql-action/git/ref/tags/v4.39.4` 回 annotated tag `e0462179`，解開得 commit `1bd86f2fdb4b86187fa4059f16f31a3202acc9ea`；release notes 只有一項：預設 CodeQL bundle 升到 2.27.5。
- **決策三：deferral 重整，由 7 筆變 6 筆**。
  - `rustix`：刪除。`crates/linux/Cargo.toml` 已是 `=1.1.6`（本 fork 為 RUSTSEC-2026-0486 改的，見 `docs/DIVERGENCE.md`），等於 crates.io 最新版，上游 `main` 現在也釘 `=1.1.6`，沒有東西可擱置。
  - `zbus`：`deferredLatest` 6.2.1 → 6.5.0。上游 `main` `e8934a5e` 仍釘 `=5.19.0`，所以中期列「跟上游升 zbus 6」沒有觸發。`deny.toml` 的理由這次對照了 crates.io 中繼資料：5.19.0（2026-08-09）是最新的 5.x 且有 `blocking-api` feature，6.5.0（2026-11-20）的 feature 清單沒有它，`crates/linux/src` 有 27 處 `zbus::blocking`。zbus 6 的 changelog 本身沒有讀，所以「6 完全沒有 blocking API」只有 feature 清單這一層證據。
  - `futures-util`、`actions/download-artifact`、`setup-node`、`setup-python`、`upload-artifact`：維持擱置，`deferredLatest` 不變（最新版自 2026-11-02 沒動），理由補上這次查到的事實：上游 `main` `e8934a5e` 的釘版與本 fork 相同。不升的依據仍是 ADR-006 第 4 點（檔案歸上游，改了日後同步衝突）；`futures-util` 另外無法在 Windows 主機驗證，因為 `agent-desktop-linux` 在這裡不編譯。
- **之後 deferral 再失效時**：先 `git fetch upstream` 並 `git grep <名稱> upstream/main -- crates/linux/Cargo.toml .github/workflows` 看上游釘版。上游已升就走 commit 軸同步、刪 deferral；上游沒升就把 `deferredLatest` 與理由裡的查核日期、上游 commit 一起更新。只改 `deferredLatest` 不補證據不算數。
- **合併上游時**：上游的 `RUSTSEC-2026-0543` 例外會隨下一次同步進到 `deny.toml`。那時 `Cargo.lock` 的 `uiautomation` 留在 0.25.3 以上並刪掉那筆例外；若保留，它就成了沒有對象的例外（cargo-deny 對這種例外預期只發警告，這一點沒有實測）。
- **驗證（Windows 11 本機，Rust 1.89.0，新 lock）**：
  - `cargo deny --locked check advisories licenses bans sources`（cargo-deny 0.20.2，與 workflow 同版）：`advisories ok, bans ok, licenses ok, sources ok`；`Cargo.lock` 已無 chrono。
  - `cargo fmt --all -- --check`、主機套件的 `cargo build --locked`、`cargo clippy --locked … --all-targets -- -D warnings`、`cargo check -p agent-desktop-core --all-targets --target x86_64-pc-windows-msvc` 皆 exit 0；`cargo tree -p agent-desktop-core` 不含平台 crate。`pwsh -NoProfile -File tools/dev_check.ps1 -Full` 全綠（衛生測試 46 筆、差異清單 95 路徑）。
  - `python tools/check_dependency_freshness.py --strict`（帶 `GITHUB_TOKEN`）exit 0：6 筆 `DEFERRED`、0 筆 `REVIEW UPDATE`。
  - 測試（`scripts/cargo-test-isolated-home.sh`）：`-p agent-desktop-core --lib` 1590 passed／0 failed；`-p agent-desktop` 與 `-p agent-desktop-ffi --tests` 全過；`-p agent-desktop-ffi --lib` 過。
  - `-p agent-desktop-windows --lib` **沒有全綠**：1488 passed／4 failed／6 ignored（422 s，機器同時有其他工作在跑，CPU 約 39%）。4 筆都是逾時類：`an_expired_deadline_mid_click_posts_corrective_up_with_enrichment`（8 ms 期限，回 `NotDelivered`）、`success_path_includes_process_guard_contention`（lock timeout）、`opening_the_action_center_round_trips_into_the_snapshot` 與 `an_open_shell_surface_resolves_through_the_adapter_seam_and_roots_a_tree`（action center 5 s 期限，實際 6～31 s）。單獨重跑後兩筆通過。另外兩筆用同一台機器、同一時段做新舊 lock 對照：mouse 那筆新 lock 8 次紅 4 次、舊 lock（`uiautomation 0.25.0`）8 次紅 7 次；action center 那筆新舊都是 3 次紅 1 次。舊 lock 一樣紅，所以沒有證據指向這次升級；但「安靜桌面全量連跑 3 次皆綠」（ADR-012）這次沒有達成，也沒有嘗試。
  - **環境陷阱**：這台機器的使用者環境設了 `AGENT_DESKTOP_HOME`，它優先於測試包裝腳本換掉的 `HOME`，會讓 core 的 session／trace 測試與 `windows_private_file_install` 共用真實資料目錄而失敗（第一次跑 core 7 筆、binary 2 筆紅）。清掉後上述全過。**已解決（2026-11-22）**：`scripts/cargo-test-isolated-home.sh` 現在自行 `unset` `AGENT_DESKTOP_HOME`、`AGENT_DESKTOP_SESSION`、`AGENT_DESKTOP_AGENT_ID`、`AGENT_DESKTOP_MCP_ALLOW`、`AGENT_DESKTOP_MCP_FILE_ROOT`，不必再手動清；`tests/fork/test_isolated_test_wrapper.py` 釘住「呼叫端設的覆寫變數不會傳到 cargo」。修前（變數仍設在環境）core `--lib` 1588 passed／2 failed 加子行程測試失敗，修後 1590 passed／0 failed，`-p agent-desktop` 全過。
- **重新考慮條件**：`uiautomation` 0.25.2 或 0.25.3 被 yank（`deny.toml` 的 `yanked = "deny"` 會讓 `Supply Chain` 轉紅），或 Windows live 測試出現可歸因於這次升級的行為差異。那時退回 0.25.0 並照上游加例外。

---

## ADR-014: 第三次上游審查，追蹤 v1.3.1（2026-11-21）

- **日期**：2026-11-21
- **狀態**：Accepted
- **觸發**：`Upstream check` failure；上游 2026-11-13 發布 `v1.3.1`（`b0b7277`）。
- **快照**：上游 `main` tip 為 `e8934a5e`；release 軌（`track: release`、`ticket_cutoff: release`）審至 `v1.3.1`（`b0b7277bea09b770ef9d1fb45aad667bc432cd57`）。release 之後的 6 個 main commit 留至下一個 release。PR 軸審至 #680（新增 71 筆）、issue 軸審至 #684（新增 31 筆）。
- **拒收條件掃描**：71 筆 PR 經逐筆 diff 檢查，零命中拒收特徵（無長串混淆碼、無 `eval(`、無 `new Function(`、無 `global.require`、無長 base64、無零寬控制字元）。
- **commit 軸（12 筆，`5e0491a` 至 `b0b7277`）**：
  - `5e0491a`（#376）：延後。改動達 146 檔（+6755/-1343），雖以 macOS 原生選單與生命週期為主要動機，但重構了跨平台 post-action observation、surface target 與 ref owner 機制，更動 `crates/core` 65 檔（不含測試為 39 檔）與 Windows tree 2 檔（`observe.rs`、`surfaces.rs`），並與本 fork ADR-011 差異檔（`crates/core/src/lib.rs`、`refs/resolve_errors.rs`、`refs/resolve_saved_ref.rs`）重疊。因改動巨大且 fork 僅發行 Windows 版，延後至下一次版本整體合併評估。重看觸發條件：下一次上游版本合併、或在 Windows 上重構 surface/observation 機制時。
  - `b43ac4f`（#573）：不適用。macOS 專屬 libproc 行程清單。
  - `77149fd`（#589）：略過。文件微調（本機所有帳號皆可觸及 --cdp 連接埠）。
  - `ab7dfb2`（#602）：延後。修復跨平台 session、trace write budget、wait_event liveness、MCP call cancellation 等邊界狀態機（#597–#601）。上游作者內文自述「Not verified on macOS or Windows」；雖 `git apply --check` 可乾淨套用且與 fork 差異檔無文字衝突，但改動涉及核心狀態機與 `src/mcp/calls.rs`。本 fork 在 ADR-011 剛建置了嚴格的 MCP Confinement 安全邊界，挑揀將增加 15 檔產品差異並破壞 divergence ledger，在缺乏 Windows 實機多 session 併發壓測下直接引入具有狀態機迴歸風險。重看觸發條件：(a) 下一次上游 release 合併時整批評估納入；(b) 本 fork 遇到 #597–#601 任一 issue 表現（如 MCP 取消 call ID 競態或 session 結束 refstore 清理異常）；(c) 在 Windows 實機完成包含 MCP Confinement 與多 session 併發的 live E2E 驗證。
  - `8e8dd7c`（#622）：略過。apps/docs 升級 TypeScript 7，fork 不發布文件站且依賴已固定。
  - `c559ecf`（#505）：延後。跨平台 sandbox 命令框架，與本 fork ADR-011 的 MCP 安全隔離（ChildSetup/confinement）強烈衝突，且目前無 Windows sandbox 實作。
  - `0217868`（#506）：不適用。macOS VM sandbox 實作。
  - `54855b6`（#642）：略過。單一 post-action 測試 VirtualClock 推進。
  - `a776595`（#641）：略過。上游 1.3.0 release bump。
  - `947b051`（#670）：已包含。上游 rustix 1.1.6 修復 RUSTSEC-2026-0486（commit `947b051`），本 fork 在 `crates/linux/Cargo.toml` 與 `docs/DIVERGENCE.md:54` 早已先行釘選 `=1.1.6`（註：ADR-006 當初為 `=1.1.5`，後續在 DIVERGENCE 升級至 1.1.6）。
  - `2f65070`（#672）：不適用。macOS vmhost.swift 修正。
  - `b0b7277`（#680）：略過。上游 1.3.1 release bump。
- **PR 軸（71 筆，#570 至 #680）**：
  - 10 筆已合進 main（#573、#589、#602、#622、#641、#642、#670、#672、#673、#680），見 commit 軸；#673 為 macOS sandbox host key 限制，不適用。
  - 1 筆合進堆疊分支（#675 合進 `laf/sandbox-guest-hardening`），macOS guest agent，不適用。
  - 5 筆關閉未合併（#572、#580、#621、#624、#626）：macOS 專屬、已被取代或不適用。
  - 55 筆開啟中：其中 Windows 相關重點項目（#586、#613、#614、#615、#620、#630、#634、#643、#645、#646、#651、#655、#662、#663、#679）：
    - #646（EnumWindows sandbox 失敗）：不採用，本 fork ADR-007 早已實作 `attach_input_desktop()`。
    - #634 處於 Draft 草稿狀態，不列入 monitored 釘選，等正式就緒或合併。
    - 其餘 11 筆單一修正（#586、#613、#614、#615、#620、#630、#643、#645、#651、#655、#679）列入 `monitored` 釘住 head 監看，等上游合併。
    - #662、#663 屬大型跨平台重構堆疊分支，等收口 PR 合併。
    - 40 筆 macOS/Linux/跨平台 open PR：不碰觸 fork 差異檔，等合併或不適用。
- **issue 軸（31 筆，#578 至 #684）**：
  - Windows 相關 issue（共 11 筆）：
    - #578（Windows Qt modal settings 開啟後逾時不可讀）：監看。無 PR，本機未重現，建議在遇此問題時改以鍵盤動作開啟。
    - #595（Windows WPF RadioButton 無頭點擊逾時）：等對應 PR #630 合併。
    - #611（Windows 檔案對話框 combobox SetValue 未同步至子 edit）：不採用（上游 closed as not planned）。上游判定不處理，fork 維持現狀，建議改用鍵盤輸入。
    - #617（Windows 僅具 SetFocus/ScrollTo 的編輯器未分配 ref）：監看。無 PR，提案建議新增選項分配，現階段改以座標點擊或 `--headed` 操作。
    - #618（Windows Git Bash shim 殘留 Node launcher）：等對應 PR #613 合併。
    - #619（Windows cursor overlay 於 npm 安裝因後綴 exe 名稱拒絕啟動）：等對應 PR #614 合併。
    - #623（Windows 多行程 tray apps 無法存取）：等對應 PR #643 合併。
    - #644（Windows 11 action-center 以 Win+A 觸發導致逾時）：等對應 PR #645 合併。
    - #647（Windows wait --text 於深層 Chromium/Electron 節點假陰性逾時）：監看。無 PR，暫以 snapshot 輪詢或 `--wait-for` 搭配 fresh ref 繞過。
    - #653（Windows 原生 shim 在 non-ASCII 安裝路徑因編碼中斷）：等對應 PR #655 合併。
    - #677（Windows 11 build 26200 每筆 snapshot 回 Access denied）：監看。無 PR，回報者已重開（reopened），維護機（build 26300）未重現，持續追蹤。
  - 上游狀態機與核心修復（5 筆）：#597、#598、#599、#600、#601 已由上游 PR #602（commit `ab7dfb21`）修復關閉。
  - 文件錯誤（1 筆）：#649 open（說明 16 個錯誤碼但表格列 17 個），對應 PR #678 仍 open 未合進 main；本 fork 不發布文件站，等上游合併。
  - 其餘跨平台／macOS／Linux 專屬或建議項（14 筆）：#581、#593、#605、#607、#608、#609、#625、#627、#629、#648、#652、#654、#656、#674，監看或不適用。
- **水位**：`reviewed_through` 設為 `b0b7277bea09b770ef9d1fb45aad667bc432cd57`、`reviewed_release` 為 `v1.3.1`、`reviewed_date` 為 `2026-11-21`、`reviewed_pr_through` 為 680、`reviewed_issue_through` 為 684。`monitored` 在既有 7 筆外新增 11 筆 Windows open PR head。

## ADR-015: 收窄 push 觸發，降低 Actions 用量（2026-12-02）

- **觸發**：2026-12-02 Actions 頁出現「Workflows are not currently being run on this fork due to the scale of GitHub Actions usage」橫幅（`repo-fleet-ops` `actions_banner.check_repo` 匿名檢查回 `suspended`；API 仍回 `enabled:true`）。重開前先讓純文件提交不再開 macOS／Windows runner，比照艦隊標準 `codex-chatgpt-web` `1639558`。
- **決策**（只動 `push`；`pull_request`、`schedule`、`workflow_dispatch` 一律不過濾，必要檢查不會卡 pending）：
  - `ci.yml`、`supply-chain.yml`：`paths-ignore` `README.md`、`CHANGELOG.md`、`FORK.md`、`ROADMAP.md`、`docs/**`、`tools/upstream_baseline.json`。`supply-chain` 不收窄成只看依賴檔：它也跑 gitleaks（掃 commit 歷史）與 zizmor（掃 workflow），秘密與 workflow 改動可能出現在任何程式提交。
  - `codeql.yml`：`paths` 只列它掃的語言：`crates/**`、`npm/**`、`**/Cargo.toml`、`Cargo.lock`、`**/*.{js,mjs,cjs,ts,tsx}`（分列五行）、`.github/codeql/**`、`.github/workflows/**`（`actions` 語言掃全部 workflow，不只 `codeql.yml` 自己）。
  - `fork-maintenance.yml`（`windows-latest`）：只略過 `README.md`、`CHANGELOG.md`；`docs/**` 與 `FORK.md` 仍觸發，因為 `dev_check.ps1 -Full` 會檢查差異清單與文件。
  - 其他 workflow 本來就只在 `workflow_dispatch`、`pull_request` 的 `paths` 或依賴檔 `paths` 觸發，不變。
- **代價**：純文件提交直接推 `main` 時，`ci`、`supply-chain` 不在遠端跑；本機 `tools/dev_check.ps1` 仍是推送前閘門，`supply-chain` 每週排程會補掃歷史。
- **還原**：刪掉四個檔案 `push` 下新增的 `paths`／`paths-ignore` 區塊與註解即可。
- **重新考慮條件**：重開後仍再被停權（要再砍 macOS／Windows 矩陣），或出現只有遠端才抓得到、卻因文件提交被略過的問題。

## ADR-016: apps/docs 的 glob、minimatch、cross-spawn 漏洞用 overrides 升版（2026-12-02）

- **觸發**：Dependabot #9（glob，moderate，修於 14.0.6）、#10（minimatch，moderate，修於 11.0.8）、#11（minimatch，high，修於 11.0.7），皆在 `apps/docs/pnpm-lock.yaml`。`pnpm audit` 另報 critical `cross-spawn` 7.0.6（GHSA-ghv9-86vm-4v8m，Windows 命令注入，修於 7.1.0），經 `@vercel/geistdocs>@vercel/oidc>@vercel/cli-…` 帶入，Dependabot 當時沒有對應警示。
- **決策**：沿用 ADR-010 的做法，只改 `apps/docs/pnpm-workspace.yaml` 的 `overrides`：`@vercel/geistdocs>glob` 14.0.4 → 14.0.7、`minimatch` 11.0.5 → 11.0.9、新增 `cross-spawn: 7.1.2`，再 `pnpm install --lockfile-only` 重算 lock。三個版本發佈都超過 `minimumReleaseAge`（48 小時）；lock 內 integrity 與 `npm view` 一致，依賴清單沒有新增套件。
- **驗證**：`pnpm audit --audit-level=low` 剩 2 low（`esbuild` 經 `fumadocs-mdx`、`katex` 經 `mermaid`），無 moderate 以上。`tools/dev_check.ps1` 全綠。文件站本 fork 不發布，未做建置測試。
- **未處理（2026-12-02 查證）**：上述 2 low 不用 override 硬升，宣告範圍都不接受修補版。
  - `esbuild` ≥0.28.1：`fumadocs-mdx@14.0.4` 宣告 `^0.27.0`。同主版的 `fumadocs-mdx@14.3.2` 已改宣告 `^0.28.0`，但 `apps/docs/package.json` 與 `@vercel/geistdocs` 都釘 `14.0.4`，改它等於動上游檔（ADR-006 第 4 點）。漏洞只在跑 esbuild dev server 時可讀檔，本 fork 不發布文件站。
  - `katex` ≥0.18.2：`mermaid` 11.x 最新 11.17.2 宣告 `^0.16.47`，要 `mermaid` 12（`^0.18.0`）才接受，屬跨主版。漏洞要先有原型污染才能利用。
  - 重看條件：上游 `apps/docs` 把 `fumadocs-mdx` 升到 14.3 以上或 `mermaid` 升到 12，或任一漏洞升為 moderate 以上。
- **重新考慮條件**：上游 `apps/docs` 自己升到這些版本以上時，刪掉對應 override。

## ADR-017: apps/docs 的 dompurify 與 minimatch 補丁版（2026-12-09）

- **觸發**：Dependabot 安全更新連續失敗（`security_update_not_possible`）：#13（dompurify <3.5.0，high）、#12（dompurify，medium）、#14（minimatch ≤11.0.9，low）。minimatch 是 ADR-016 把 override 釘在 `11.0.9`，Dependabot 無法繞過 override；dompurify 由 `mermaid` 以精確版本 `3.4.17` 宣告。
- **決策**：只改 `apps/docs/pnpm-workspace.yaml` 的 `overrides`：`minimatch` 11.0.9 → 11.0.10、新增 `dompurify: 3.5.1`（發佈已超過 `minimumReleaseAge` 的 2 天），以 pnpm 11.1.3 重產鎖檔。
- **驗證**：`pnpm audit` 剩 2 low（`esbuild`、`katex`，理由同 ADR-016）；`pnpm install --frozen-lockfile` 與 `pnpm run build`（Next.js 靜態建置）成功。
- **重新考慮條件**：上游 `mermaid` 自己宣告 dompurify >=3.5.0 時，刪掉 `dompurify` override；minimatch 同 ADR-016。

## 2026-12-25：文件站的 parse5、es-toolkit 告警

`apps/docs/pnpm-workspace.yaml` 的覆寫加入 `parse5` 8.1.1（GHSA-wp8c-jm64-5g84）與 `es-toolkit` ^1.53.1。只影響文件網站，不影響 `agent-desktop` 執行檔。上層套件自己採用修正版時移除。

## ADR-018: 併入上游 v1.4.1（2026-12-25）

- **觸發**：上游 2026-12-09 發 `v1.4.1`（`e00ed7ab`）。檢查器列出 106 個 commit、150 筆 PR（#681 至 #877）、26 筆 issue（#685 至 #899），17 筆釘住的 PR 全部已關閉。
- **決策**：以 `git merge --no-ff` 併入 `v1.4.1`；上游的 tag 不推到 origin。
- **取回上游版本（本 fork 的改法退役）**：
  - 桌面附加：上游在列舉失敗時自己附加預設桌面（`attach_default_desktop`），本 fork 的 `attach_input_desktop()`（ADR-007）與它在視窗列舉、GDI 截圖、FFI 測試的呼叫移除。
  - 相同控制項的建議文字：上游已不再建議用座標點擊挑選（ADR-011 F5）。
  - `ProvisionalHandle`（ADR-011 F6）：只是型別包裝，上游已重寫這段輪詢，不再維護。
  - 上游刪掉的 Windows、Linux live 測試與測試程式（#663），本 fork 對它們的穩定度修正一併刪除。
- **保留**：
  - ref 沒有 window id 且同一行程有多個視窗時拒絕，不取第一個（ADR-011 F7）。
  - 啟動程式、`--cwd` 與檔案參數拒絕網路與裝置路徑。
  - MCP 預設關閉 `launch`、`batch`、檔案輸出、`session gc`、CDP。
  - `require_private` 接受 OWNER RIGHTS 與 CREATOR OWNER，session 根目錄也做私有檢查。
- **併入時補上的限制（上游新功能會繞過本 fork 防線的地方）**：
  - `sandbox`（新指令）能安裝供應者並在來賓系統執行指令。MCP 只開放 `list` 與 `status`，其餘要 `--allow-sandbox`。
  - `sandbox exec` 在 `main` 提前分支，不經過一般的政策檢查，所以在分支前先查 MCP 限制；這個子行程不帶全域參數，但一樣帶著限制的環境變數。
  - 批次項目只呼叫 `preflight`、不經過上游新的 `admit`；兩個入口都先查檔案路徑與 MCP 限制。
  - `launch` 新增從 `App Paths` 登錄機碼找程式。登錄值是網路或裝置路徑時，在開檔前略過。
- **PR 軸（150 筆）**：90 筆已合併，隨本次併入（部分先合進堆疊分支，再隨收尾 PR 進 `main`）。46 筆關閉未合併，不採用；其中 Windows 的 #686、#690、#693、#752、#753、#754 是社群版本，對應的 issue 都已結案。14 筆仍開啟：
  - #794（舊式 GDI 截圖標成不透明）、#820（`check_architecture.py` 自我測試在 Windows 的路徑問題，本 fork 已有等效的一行修正）列入 `monitored`。
  - 其餘 12 筆是 Linux、游標動畫、文件測試與 `--since` 差異快照（#741），等合併。
- **issue 軸（26 筆）**：22 筆已關閉。仍開啟 4 筆：#691（執行檔未簽章被 Smart App Control 擋，本 fork 不簽章）、#747（拖放檔案的功能提案）、#757（Linux）、#821（文件測試）。先前監看的 #578、#617、#647、#677 上游都已關閉。
- **監看項目**：先前 17 筆已關閉的移除，#400 沒變、保留。
- **水位**：release `v1.4.1`、PR #877、issue #899，都是檢查器報告寫的上限。
- **重新考慮條件**：上游自己為 MCP 加入預設關閉的限制時，改用上游的做法。

## 2026-12-26：CI 只在 Windows 跑

- 維護者只用 Windows。`ci.yml` 移除 macOS 的 `Test` 與 `Test (Linux)`，`FFI Panic Guard` 只留兩個 Windows 目標。
- 原本只在被移除的工作裡跑的檢查都留著：原始碼規則、架構邊界、政策分離移到 `Format`；npm 套件、發佈腳本、檢視器測試移到 `Test (Windows)`；標頭核對與替身轉接層測試改在 x64 Windows 目標跑。
- `release.yml`（只在上游 repo 執行）與 `release-dry-run.yml`（六平台建置演練）在 GitHub 上停用，檔案保留；可用 `gh workflow enable` 復原。
- macOS、Linux 的產品程式碼照上游保留，本 fork 不驗證它們。
- 追蹤紀錄只等鎖 50 毫秒，等不到就放棄那一筆，以免拖慢指令。CI 很忙時 `trace_on_session_writes_segment_without_explicit_trace_flag` 會因此失敗，測試改成最多試 20 次；產品行為不變。

## 2026-12-28 Windows 實機驗收暫緩

基底 `7035f969a`。前置檢查無法確認桌面已隔離，未啟動開始功能表、Windows 完整程式庫或 E2E 測試。沒有擷取畫面或操作剪貼簿。保留原有時限、例外清單和發版條件。

下一次須在可獨占、沒有私人視窗的桌面，先確認能還原剪貼簿並不留截圖。依 [Windows 程式庫診斷](WINDOWS-LIB-TESTS.md) 與 [E2E 說明](../../tests/e2e-windows/README.md) 分開記錄結果。桌面租約只能協調使用租約的工具，無法證明畫面適合擷取。

## ADR-019: zbus 升到 5.19.1（2026-12-30）

- **脈絡**：`Supply Chain` 因 zbus 5.19.0 的新公告失敗：帶未知標頭的訊息會讓程式與 D-Bus 斷線。修正版是 5.19.1 或 6.9.0 以上。
- **決策**：`crates/linux/Cargo.toml` 兩處與 `Cargo.lock` 改用 5.19.1。上游 `main`（`433a9ca36`）還釘在 5.19.0，所以這是本 fork 的例外，不照 ADR-013 等上游。不升 6.x：6.9.0 到 6.11.0 都沒有 Linux 後端用到的 blocking API。
- **影響**：只影響 Linux 後端，維護者用的 Windows 版不含 zbus。這台電腦沒有 `cargo`，鎖檔依 crates.io 索引的校驗碼手動更新，由 CI 的 `cargo check --locked` 與 `cargo deny` 驗證。
- **重新考慮條件**：上游改釘 5.19.1 以上時，同步改用上游版本。

## 2026-12-31：文件站的 minimatch 升到 11.0.25

沿用 ADR-017 的做法，`apps/docs/pnpm-workspace.yaml` 的覆寫由 11.0.10 改為 11.0.25，修 Dependabot #19（GHSA-p9q2-3w37-w9wr，中）。以 pnpm 11.1.3 重產鎖檔，乾淨安裝與 Next.js 建置通過。只影響文件網站，不影響 `agent-desktop` 執行檔。移除條件同 ADR-016。

## 2027-01-01 文件站的 glob 和 YAML 依賴

- Dependabot [#20](https://github.com/SanHsien/agent-desktop/security/dependabot/20)、[#21](https://github.com/SanHsien/agent-desktop/security/dependabot/21) 指向 `@vercel/geistdocs` 使用的 `glob`。維持原覆寫範圍，升到 15.0.14，配套使用 `minimatch` 11.0.26。`fumadocs-mdx` 已接受 `js-yaml` 4.3.3，只更新鎖檔。保留 48 小時版本冷卻期。
- 在 Windows 以 pnpm 11.1.3 乾淨安裝，從兩個實際使用套件載入依賴。`glob` 搜到 44 個 MDX 檔，YAML 解析通過。`fumadocs-mdx`、`pnpm run typecheck`、`pnpm exec next build` 通過，184 個靜態頁面產生完成。未同步外部搜尋索引或發布網站。
- `pnpm audit` 從 7 筆降到 2 筆，剩餘 `esbuild` 和 `katex` 均為低風險。依 ADR-016，待上層套件接受修補版本再更新。上游移除覆寫的條件見[分歧清單](../DIVERGENCE.md)。桌面執行檔和 Linux 依賴均未變更。

## ADR-020: 再減一次 Actions 用量，並升 zbus 5.19.3（2027-01-01）

- **觸發**：ADR-015 之後 fork 仍再被停權，符合它的重新考慮條件。12 月每次程式推送約開 13 個工作；CodeQL 的 Rust 分析一項就 12 分鐘，ARM64 測試與 x64 測試各約 6 分鐘。
- **決策**：
  - `ci.yml`：一般推送不跑 `Test (Windows ARM64)`、ARM64 的 FFI guard 與兩邊測試數比對。PR、手動觸發，以及訊息以 `chore(release)` 開頭的發版提交照跑。
  - `Docs build` 移到 `docs-build.yml`，只在 `apps/docs/**` 改動時跑；`ci.yml` 的推送略過 `apps/docs/**`，文件網站的套件更新不再帶起 Rust 測試。`supply-chain.yml` 仍會跑，因為它掃秘密。
  - `codeql.yml`：拿掉 `push`，保留 PR、每週排程與手動。
- **不變**：必過檢查 `Test (Windows)`、`Format`、`Rust 1.89 MSRV`、`FFI Panic Guard (x86_64-pc-windows-msvc)` 的名稱與 PR 觸發。
- **套件**：`zbus` 5.19.3、`zvariant` 5.15.2 修 RUSTSEC-2026-0740、RUSTSEC-2026-0741、RUSTSEC-2026-0752，只影響 Linux 後端。維護者 12-30 曾指定那一輪保留原狀；升級推上後才發現，01-01 維護者同意保留升級。
- **代價**：只在 ARM64 出錯的問題，要到 PR、手動觸發或發版才看得到；CodeQL 的新發現最多晚一週。
- **還原**：刪掉 ARM64 工作的 `if` 與 FFI 矩陣的條件、把 CodeQL 的 `push` 加回來、把 `Docs build` 搬回 `ci.yml`。
- **重新考慮條件**：再被停權時，改成一般推送只留 `supply-chain.yml`，其餘由手動觸發。
