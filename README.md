# ed-refactor

把舊版 Java Web 系統（Struts、JSP、ExtJS、Servlet）重構成 Spring Boot + MyBatis + React / TypeScript 的 skill。也支援純 API 專案。預設採 Garmin 慣例，參考架構有不同寫法時照參考架構。

以畫面、文件、實作三階段進行，只在三個階段完成時停下來確認。文件寫入 `docs/modernization` 的 00 至 09。建議與待確認只看 09。已經有 `docs/modernization` 的專案要改行為、刪 API 或精簡程式時，走變更流程。

## 安裝

把這個 repo 放到 skill 目錄，目錄名稱必須是 `ed-refactor`：

```
%USERPROFILE%\.grok\skills\ed-refactor
%USERPROFILE%\.claude\skills\ed-refactor
```

| 工具 | 讀取的位置 |
|---|---|
| Grok CLI | `%USERPROFILE%\.grok\skills` |
| Claude Code | `%USERPROFILE%\.claude\skills` |
| GitHub Copilot CLI | `%USERPROFILE%\.copilot\skills`，也會讀 `%USERPROFILE%\.claude\skills` |
| Codex CLI | `%USERPROFILE%\.codex\skills` 或 `%USERPROFILE%\.agents\skills` |
| Cursor | `%USERPROFILE%\.cursor\skills`，也會讀 `.claude\skills` 與 `.codex\skills` |
| IntelliJ | 沒有自己的 skill 目錄。AI Assistant 裡的 Grok、Codex、Cursor 代理各讀上面自己的位置 |

只保留一份實體目錄，其他位置用 junction 指過去，避免各工具讀到不同版本：

```powershell
New-Item -ItemType Junction -Path "$env:USERPROFILE\.claude\skills\ed-refactor" -Target "$env:USERPROFILE\.grok\skills\ed-refactor"
```

這個 repo 與安裝目錄是兩份時，改完要同步：

```powershell
robocopy C:\github\ed-refactor "$env:USERPROFILE\.grok\skills\ed-refactor" /MIR /XD .git .idea
```

`/MIR` 會刪掉目的地多出來的檔案，先確認目的地沒有只存在那裡的修改。

## 使用

輸入 `/ed-refactor`（Codex 是 `$ed-refactor`），或在對話裡提到舊系統的重構、現代化、遷移到 Spring Boot / React。

| 要做的事 | 說法 |
|---|---|
| 從頭開始 | 「用 ed-refactor 重構 `<舊系統路徑>`」，依序回答六個問題 |
| 只做一個階段 | 「只做文件階段」 |
| 續作 | 「繼續 ed-refactor」，會從 `docs/modernization/README.md` 的階段狀態表接著做 |
| 改已完成的專案 | 在新專案目錄裡說要改什麼，會走變更流程 |

## 內容

| 路徑 | 用途 |
|---|---|
| `SKILL.md` | 流程、規則、觸發條件 |
| `references/screens.md` | 畫面階段 |
| `references/legacy-discovery.md` | 舊系統盤點的做法 |
| `references/docs-spec.md`、`project-parameters.md` | 文件階段：00 至 09 的必備內容、專案參數 |
| `references/implementation.md`、`conventions.md`、`checklist.md` | 實作階段：流程、慣例、完成前清單 |
| `references/change.md` | 已完成專案的變更 |
| `references/lessons.md` | 每條規則的來由。只在修改 skill 時讀 |
| `scripts/scan-legacy.ps1` | 掃描舊系統的入口、引用、filter、共用元件、資料庫呼叫點與大檔索引 |
| `scripts/verify-docs.ps1` | 文件完成前自動檢查 |
| `scripts/verify-impl.ps1` | 實作或變更完成前自動檢查 |
| `scripts/selftest.ps1` | 三支腳本的自我測試。修改腳本後執行 |

腳本在 Windows PowerShell 5.1 與 pwsh 都能執行，都不修改舊系統與新程式。`.ps1` 要存成含 BOM 的 UTF-8，否則 5.1 讀不了中文；`.md` 存成不含 BOM 的 UTF-8。

## 限制

- 舊系統是 Java Web（Struts 1/2、Servlet、JSP）。`scan-legacy.ps1` 認得 `struts*.xml`、`struts-config*.xml`、`web.xml`、Spring bean 設定與常見 annotation；其他框架要靠人工盤點。
- 行為有沒有保留，靠從原始碼整理的行為案例與新程式上的測試判斷。沒有舊系統或測試資料庫可以執行時，資料庫與外部系統的部分只能列為未驗證。
- 檢查腳本是字面與結構比對，會有誤判，也有抓不到的問題。
- 不做部署、不提交、不改資料庫。

## 修改這個 skill

先讀 `references/lessons.md`。改完腳本後執行 `scripts/selftest.ps1`（Windows PowerShell 5.1 與 pwsh 各一次），再對一個真實專案執行三支腳本，最後同步到安裝目錄。
