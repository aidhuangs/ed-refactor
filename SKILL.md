---
name: ed-refactor
description: >
  把 Garmin 舊版 Java Web 系統（Struts、JSP、ExtJS、Servlet、JDBC）重構成 Spring Boot + MyBatis + React / TypeScript 新專案，也支援純 API 專案。
  以「畫面 → 文件 → 實作」三階段進行：畫面直接做在新程式目錄，文件寫滿 docs/modernization 的 00 至 08 並逐一盤點舊 HTTP 入口，
  只在三個階段完成時停下來確認，附自動檢查腳本。
  只要使用者提到舊系統的重構、改寫、現代化、遷移、搬到 Spring Boot 或 React、盤點舊 API、產生 modernization 文件，
  或輸入 /ed-refactor，即使沒有指名這個 skill 也應使用。
---

# ed-refactor

用繁體中文回覆。三個階段依序執行。只在該階段的完成回報時停下來等確認：

1. 畫面產生完成。
2. 文件產生完成。
3. 實作完成。

純 API 專案沒有畫面階段，只有文件與實作兩個確認點。

使用者指定階段時，只做那個階段，做完就停。未指定時，從尚未完成的第一個階段開始。確認後才進入下一階段。階段進行中不再停下來詢問。

## 參考檔案

每個階段開始時，先讀該階段的必讀檔全文，再動手。不憑記憶執行，不跳讀。

| 階段 | 必讀 |
|---|---|
| 畫面 | [references/screens.md](references/screens.md)、[references/conventions.md](references/conventions.md) 的「前端」 |
| 文件 | [references/docs-spec.md](references/docs-spec.md)、[references/project-parameters.md](references/project-parameters.md) |
| 實作 | [references/implementation.md](references/implementation.md)、[references/conventions.md](references/conventions.md)、[references/checklist.md](references/checklist.md) |

## 進度與續作

三個階段常跨多個 session。`docs/modernization/README.md` 第一節是「階段狀態」表，每個確認點都更新（階段、狀態、確認日期、備註）。開始時先讀這張表判斷從哪裡續作；畫面階段尚未產生 README 時，以新程式目錄是否已有頁面判斷。表與實際檔案不一致時，以實際檔案為準並更新表。

## 檢查腳本

重複又容易漏的檢查交給腳本，人工只看腳本無法判斷的項目。腳本在本 skill 目錄的 `scripts/`，Windows PowerShell 5.1 與 pwsh 都能執行，失敗時 exit code 為 1。

| 時機 | 命令 |
|---|---|
| 文件完成回報前 | `powershell -ExecutionPolicy Bypass -File <skill目錄>/scripts/verify-docs.ps1 -Root <新程式目錄>` |
| 實作完成回報前 | `powershell -ExecutionPolicy Bypass -File <skill目錄>/scripts/verify-impl.ps1 -Root <新程式目錄> -ReferenceName <參考專案名稱>`，純 API 加 `-ApiOnly` |

腳本 FAIL 要修正後重跑，不可只在回報裡說明。腳本誤判時，在回報寫出誤判的檔案與理由。

## 開始前的問答

一次只問一個問題，等使用者回答後再問下一個。使用者在同一則訊息裡已經給過的答案，跳過該題。路徑不存在，或與另外兩個目錄相同時，只重問該題。

1. 詢問參考架構的路徑。說明這個目錄只讀。開始後先讀它的 README.md 專案結構，以及 frontend/package.json。目錄、版本、CSS、分層、錯誤格式照這兩份。
2. 詢問舊系統的路徑。說明這個目錄只讀，用來查實際行為。
3. 詢問新程式目錄的路徑。說明畫面、文件與前後端都寫在這裡，目錄可以尚未存在。目錄不存在時，在開始寫入的階段建立它。
4. 詢問專案類型：Web 畫面加 API，或純 API。舊系統只有 JSON、XML 或檔案回應而沒有使用者頁面時，把純 API 放在第一個選項。
5. 詢問這次的階段：畫面、文件、實作，或依序。依序表示從尚未完成的第一個階段開始。純 API 不提供畫面選項。
6. 詢問畫面清單。請使用者整份貼上。每一頁包含名稱、選單文字、用途、欄位、按鈕、假資料要示範的狀態、這頁不做。頁數不限。使用者回覆「從舊系統整理」時，依 [references/screens.md](references/screens.md) 從舊系統整理並直接做畫面。文件階段或實作階段已經有畫面時，改問是否沿用；回覆「沿用」就不重做畫面。純 API 跳過本題。

問答完成後立刻開始該階段。文件一律寫入 `<新程式目錄>/docs/modernization`，不再詢問文件輸出目錄。參考架構、舊系統、新程式目錄必須彼此不同。三個階段都只寫入新程式目錄。

不在問答中詢問部署、Vault、namespace 等專案參數。這些參數在文件階段從舊系統與參考架構整理進 `00-project-parameters.md`，實作前與 `Q`、`D` 一起列給使用者。

## 來源優先順序

1. 使用者在實作前補充的說明，只覆蓋被補充的項目。
2. 已確認的文件決定行為、範圍與專案參數。沒有補充的待確認項目，改照舊系統。
3. 已確認的畫面決定看得到的欄位、按鈕與文案。
4. 參考架構決定目錄、版本與技術分層。
5. [references/conventions.md](references/conventions.md) 補參考架構沒有定義的寫法。參考架構有不同寫法時照參考架構，並記入 04 第 9 節。
6. 舊系統用來查證，也是沒有補充時的實作依據。

已確認畫面拿掉的頁面、按鈕與欄位維持拿掉。無法從原始碼決定的行為標成「待確認」，並寫查過哪些檔案。

## 不可違反的規則

所有階段都適用，使用者補充也不能放寬前三條。

- 不複製帳號、密碼、token、私鑰或連線字串。原因：文件與程式碼會進 git，提交後就算外洩。程式裡的硬編碼憑證只記「檔案:行號有硬編碼憑證」。
- SQL 一律使用 bind 參數。原因：照抄舊系統的字串拼接，會把 SQL injection 一起搬過去。舊 SQL 只沿用條件，不沿用寫法。
- 回給前端的錯誤不帶 stack trace、例外原文或資料庫原始錯誤；這些只寫 log。原因：會洩漏資料表與內部結構。
- 舊系統的資料庫程序、函式與資料表結構不改寫、不新增。原因：同一個 schema 通常還有其他系統在用。後端只負責呼叫與查詢。
- 不新增已確認範圍外的功能。舊行為只有在已確認畫面拿掉，或使用者補充時才省略。原因：使用者確認的是範圍，多做的部分沒人驗收。
- 部署檔、Vault、namespace、domain 只用 `00-project-parameters.md` 已確認的值。原因：沿用參考專案的值，會讓新服務部署到別人的 namespace 或讀到別人的密鑰。不確定就留 `{{編號}}` 佔位符。

## 常見藉口與紅旗

出現左欄的想法時，改做右欄。

| 想法 | 該做的事 |
|---|---|
| 「舊 SQL 能跑，直接搬過來」 | 只搬條件與結果欄位，改寫成 bind 參數。`${}` 只留給程式內常數，並加註解。 |
| 「先把後端全做完再接前端」 | 依 07 一支 API 一個垂直切片：後端、測試、前端接上、驗證，再做下一支。 |
| 「這個值參考專案也有，先用它」 | 查 00。沒確認就留佔位符，並列入未實作。 |
| 「這節寫個摘要就好」 | 每節要有表或逐項列舉。沒有內容就寫「無」，並寫查過哪些檔案。 |
| 「行為很明顯，不用對照舊系統」 | 回到舊系統原始碼查證，寫出檔案:行號。 |
| 「順手把旁邊的問題也修一下」 | 不修，記到 08 或完成回報的「另外發現」。 |
| 「已經寫了很多，最後再一起測」 | 每個切片做完就跑測試與型別檢查。連續約 100 行未驗證時，先停下來驗證。 |
| 「腳本 FAIL，但我覺得沒問題」 | 修正，或在回報寫出誤判理由；不可略過。 |

## 階段：畫面

依 [references/screens.md](references/screens.md) 在新程式目錄直接做可點選的假資料畫面。不建立後端，不呼叫 API，不寫文件，不寫 README。

完成回報後停：啟動命令、每頁在新程式目錄中的路徑、假資料如何切換狀態、從舊系統取捨掉的功能、確認時可移除的次要頁面。這是第一個確認點。

## 階段：文件

依 [references/docs-spec.md](references/docs-spec.md) 一次寫完 `docs/modernization` 的 `README.md` 與 `00` 至 `08`，中間不停。只新增或更新 markdown。入口多時依模組分批寫入 03，每批寫完即存檔，避免內容只留在對話裡。完成前執行 `verify-docs.ps1` 並修到全部通過。

完成回報後停：檔案清單、入口總數、新 API 總數、`Q` 編號、`D` 編號、`00` 中標成待確認的參數編號、07 選擇的切換策略、08 裡無法在本機驗證的項目數，以及 `verify-docs.ps1` 結果。這是第二個確認點。

## 階段：實作

依 [references/implementation.md](references/implementation.md) 執行。開始寫程式前，把 `Q`、`D` 與 `00` 中待確認的參數一次列給使用者；使用者回覆後，依 07 的 Phase 順序以垂直切片做完可執行的 Phase，中間不再發問。每個切片完成時專案都要能建置、測試通過。

完成前執行 `verify-impl.ps1`，再依 [references/checklist.md](references/checklist.md) 逐項確認人工項目。

可執行的 Phase 都驗證後才回報完成：實際命令、結果、`verify-impl.ps1` 輸出、checklist 每項的通過或未通過、未驗證項目、未實作項目與另外發現的問題。這是第三個確認點，回報後停。
