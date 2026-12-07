---
name: ed-refactor
description: >
  把舊版 Java Web 系統（Struts 1/2、JSP、ExtJS、Servlet、JDBC、Hibernate）重構成 Spring Boot + MyBatis + React / TypeScript 新專案時使用，也支援純 API 專案。預設採 Garmin 慣例。
  使用者提到舊系統的重構、改寫、現代化、遷移（legacy refactor、rewrite、modernization、migration）、搬到 Spring Boot 或 React、
  盤點舊 API 或舊功能、新舊 API 對照、產生或檢查 docs/modernization 文件，或輸入 /ed-refactor 時，即使沒有指名這個 skill 也應使用。
  已經有 docs/modernization 的專案要改行為、刪 API、調整規則、精簡程式或補測試時也使用。
  流程是畫面、文件、實作三階段，各階段完成時才停下來確認，附舊系統掃描與完成前檢查腳本。
  不用於：與舊系統無關的新專案、只升級套件或改建置與部署設定、工具與 IDE 問答、修改這個 skill 本身。
---

# ed-refactor

Encoding: every file of this skill is UTF-8. In Windows PowerShell read them with `Get-Content -Encoding UTF8`. If any text looks garbled, re-read it as UTF-8 before acting.

用繁體中文回覆。三個階段依序執行。只在該階段的完成回報時停下來等確認：

1. 畫面產生完成。
2. 文件產生完成。
3. 實作完成。

純 API 專案沒有畫面階段，只有文件與實作兩個確認點。

使用者指定階段時，只做那個階段，做完就停。未指定時，從尚未完成的第一個階段開始。確認後才進入下一階段。階段進行中不再停下來詢問。

新程式目錄已經有 `docs/modernization`，而使用者要改行為、刪 API、調整規則、精簡程式或補測試時，走「變更」，不重跑三個階段。

## 參考檔案

每個階段開始時，先讀該階段的必讀檔全文，再動手。不憑記憶執行，不跳讀。

| 階段 | 必讀 |
|---|---|
| 畫面 | [references/screens.md](references/screens.md)、[references/conventions.md](references/conventions.md) 的「前端」 |
| 文件 | [references/legacy-discovery.md](references/legacy-discovery.md)、[references/docs-spec.md](references/docs-spec.md)、[references/project-parameters.md](references/project-parameters.md) |
| 實作 | [references/implementation.md](references/implementation.md)、[references/conventions.md](references/conventions.md)、[references/checklist.md](references/checklist.md) |
| 變更 | [references/change.md](references/change.md)、[references/conventions.md](references/conventions.md) 中與這次修改有關的小節 |

[references/lessons.md](references/lessons.md) 是這些規則的來由，只在修改這個 skill 時讀。

## 進度與續作

三個階段常跨多個 session。`docs/modernization/README.md` 第一節是「階段狀態」表，每個確認點都更新（階段、狀態、確認日期、備註）。開始時先讀這張表判斷從哪裡續作；畫面階段尚未產生 README 時，以新程式目錄是否已有頁面判斷。表與實際檔案不一致時，以實際檔案為準並更新表。README 沒有這張表時（舊版文件），依實際檔案判斷，並補上這張表。

一個階段或一項變更用一個 session，換主題就開新的。續作，或對話被壓縮之後，先讀階段狀態表與 `docs/modernization/legacy-scan.md` 的索引，再讀需要的那一段。不重讀整個舊系統，也不憑印象回答舊行為。原因：實際紀錄裡同一個舊檔被整檔重讀二十次以上，壓縮後還遺失文件位置與規則出處。

## 腳本

重複又容易漏的工作交給腳本，人工只看腳本無法判斷的項目。腳本在本 skill 目錄的 `scripts/`，Windows PowerShell 5.1 與 pwsh 都能執行，失敗時 exit code 為 1。三支都不修改舊系統與新程式；`scan-legacy.ps1` 只寫 `-Out` 指定的檔。

| 時機 | 命令 |
|---|---|
| 文件階段開始 | `powershell -ExecutionPolicy Bypass -File <skill目錄>/scripts/scan-legacy.ps1 -Legacy <舊系統> -Out <新程式目錄>/docs/modernization/legacy-scan.md` |
| 文件完成回報前 | `powershell -ExecutionPolicy Bypass -File <skill目錄>/scripts/verify-docs.ps1 -Root <新程式目錄> -Legacy <舊系統>` |
| 實作或變更完成回報前 | `powershell -ExecutionPolicy Bypass -File <skill目錄>/scripts/verify-impl.ps1 -Root <新程式目錄> -ReferenceName <參考專案名稱>`，純 API 加 `-ApiOnly` |

腳本 FAIL 要修正後重跑，不可只在回報裡說明。WARN 逐項列進完成回報。腳本誤判時，在回報寫出誤判的檔案與理由。

## 開始前的問答

一次只問一個問題，等使用者回答後再問下一個。使用者在同一則訊息裡已經給過的答案，跳過該題。路徑不存在，或與另外兩個目錄相同時，只重問該題。

1. 詢問參考架構的路徑。說明這個目錄只讀。開始後先讀它的 README.md 專案結構，以及 frontend/package.json。目錄、版本、CSS、分層、錯誤格式照這兩份。目錄裡沒有 README.md，或 Web 專案沒有 frontend/package.json 時，重問這一題，不改找同名的其他目錄。
2. 詢問舊系統的路徑。說明這個目錄只讀，用來查實際行為。
3. 詢問新程式目錄的路徑。說明畫面、文件與前後端都寫在這裡，目錄可以尚未存在。目錄不存在時，在開始寫入的階段建立它。
4. 詢問專案類型：Web 畫面加 API，或純 API。舊系統只有 JSON、XML 或檔案回應而沒有使用者頁面時，把純 API 放在第一個選項。
5. 詢問這次的階段：畫面、文件、實作，或依序。依序表示從尚未完成的第一個階段開始。純 API 不提供畫面選項。
6. 詢問畫面清單。請使用者整份貼上。每一頁包含名稱、選單文字、用途、欄位、按鈕、假資料要示範的狀態、這頁不做。頁數不限。使用者回覆「從舊系統整理」時，依 [references/screens.md](references/screens.md) 從舊系統整理並直接做畫面。文件階段或實作階段已經有畫面時，改問是否沿用；回覆「沿用」就不重做畫面。純 API 跳過本題。

問答完成後立刻開始該階段。文件一律寫入 `<新程式目錄>/docs/modernization`，不再詢問文件輸出目錄。參考架構、舊系統、新程式目錄必須彼此不同。三個階段都只寫入新程式目錄。

不在問答中詢問部署、Vault、namespace 等專案參數。這些參數在文件階段從舊系統與參考架構整理進 `00-project-parameters.md`，實作前與 `Q`、`D` 一起列給使用者。

「變更」不做這段問答。三個路徑從 `docs/modernization/README.md` 的路徑縮寫表讀；讀不到才問。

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
- 不新增已確認範圍外的功能。舊系統沒有的驗證、長度限制與預設值也算範圍外。舊行為只有在已確認畫面拿掉，或使用者補充時才省略。原因：使用者確認的是範圍，多做的部分沒人驗收。
- 部署檔、Vault、namespace、domain 只用 `00-project-parameters.md` 已確認的值。原因：沿用參考專案的值，會讓新服務部署到別人的 namespace 或讀到別人的密鑰。不確定就留 `{{編號}}` 佔位符。
- 不丟棄工作，也不替使用者提交。不執行 commit、push、merge、reset、clean、stash、checkout 還原，不遞迴強制刪除目錄。要刪的檔案逐一刪，而且限於這次任務建立的，或文件與使用者指明要刪的。使用者明確要求時才 commit。原因：新程式目錄常有還沒提交的工作，整個目錄刪掉就救不回來。
- 資料庫只用使用者在對話裡提供的唯讀連線，只執行查詢。不從 IDE、密碼庫、設定檔或其他專案取用憑證。原因：那些憑證不是給這次任務用的，寫入或大量掃描會影響正式資料。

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
| 「這個字在 Java 定義一次就好」 | 設定只留 YAML。SQL 和前端都改讀它，不留第二份字面。見 conventions 的「業務參數只留一處」。 |
| 「這個 API 先留著，畫面已經不叫了」 | 刪端點、SQL、DTO 和只測它的測試。 |
| 「Q 還沒回答，先假設一個值」 | 照 06 的 `Q` 表「未答時」欄：照舊行為，或這個切片不做並列入未實作。假設不寫成程式。 |
| 「舊程式寫死這個值，照搬或搬進設定就好」 | 查 02 的寫死值表寫的處理方式。表上沒有就補一列並記成 `D`，不自己決定。 |
| 「編譯和單元測試都過了，可以回報完成」 | 編譯通過不代表行為相同。05 的每個 `T` 案例要有測試結果，或列進 08 的未驗證。 |
| 「順便加個長度限制或預設值比較安全」 | 舊系統沒有的限制與預設不加。 |
| 「這段看起來多餘，精簡掉」 | 驗證、權限、交易與錯誤處理不因精簡或補覆蓋率而刪改。要刪先列出來等確認。 |
| 「CSS 改這個值應該就對了」 | 先在瀏覽器重現並量測。連續兩次沒修好就停止猜測。 |
| 「把整個後端交給一個子代理」 | 一個子代理只做一個切片或一個唯讀問題，見「使用子代理時」。 |

## 使用子代理時

代理支援子代理才適用。一個子代理只做一個垂直切片，或回答一個唯讀問題。交辦內容寫明範圍、可以改的檔案、停止條件與輸出檔路徑；結果寫進檔案，不只留在對話。子代理回空結果時催一次，不自己重讀同一個範圍。原因：實際紀錄裡把整個後端交給一個子代理跑了兩小時，沒寫停止條件的子代理會自己擴大範圍。

## 完成回報

每一份完成回報都把結果分成「已驗證」與「未驗證」。已驗證附實際執行的命令與結果；未驗證附原因。沒有執行過的不寫成通過。回報最後列「返工紀錄」：這次被使用者更正的地方，各一行，註明是可以用腳本檢查、要加規則，還是只屬於這個專案。沒有就寫「無」。不自行修改這個 skill。

## 階段：畫面

依 [references/screens.md](references/screens.md) 在新程式目錄直接做可點選的假資料畫面。不建立後端，不呼叫 API，不寫文件，不寫 README。

完成回報後停：啟動命令、每頁在新程式目錄中的路徑、假資料如何切換狀態、從舊系統取捨掉的功能、確認時可移除的次要頁面、舊系統有而畫面清單沒有的次要頁面。這是第一個確認點。

## 階段：文件

先執行 `scan-legacy.ps1`，再依 [references/legacy-discovery.md](references/legacy-discovery.md) 追每個入口，依 [references/docs-spec.md](references/docs-spec.md) 一次寫完 `docs/modernization` 的 `README.md` 與 `00` 至 `09`，中間不停。只新增或更新 markdown。入口多時依模組分批寫入 03，每批寫完即存檔，避免內容只留在對話裡。完成前執行 `verify-docs.ps1` 並修到全部通過。

完成回報後停：檔案清單、入口總數、新 API 總數、行為案例 `T` 總數、`Q` 編號、`D` 編號、`00` 中標成待確認的參數編號、02 寫死值表中還沒決定處理方式的項目、07 選擇的切換策略、08 裡無法在本機驗證的項目數、09 的仍待確認項，以及 `verify-docs.ps1` 結果。這是第二個確認點。建議與待確認只從 09 列出，不在回報裡改指到其他文件。

## 階段：實作

依 [references/implementation.md](references/implementation.md) 執行。開始寫程式前，把 09 的「仍待確認」一次列給使用者；使用者回覆後，依 07 的 Phase 順序以垂直切片做完可執行的 Phase，中間不再發問。每個切片完成時專案都要能建置、測試通過。

完成前執行 `verify-impl.ps1`，再依 [references/checklist.md](references/checklist.md) 逐項確認人工項目。

可執行的 Phase 都驗證後才回報完成：實際命令、結果、`verify-impl.ps1` 輸出、checklist 每項的通過或未通過、`T` 案例中有測試與未驗證的數量、未驗證項目、未實作項目、未追蹤的檔案與另外發現的問題。這是第三個確認點，回報後停。

## 變更

依 [references/change.md](references/change.md) 執行：先列影響清單，再鎖住既有行為，改一個切片，同一回合同步文件。完成前執行 `verify-impl.ps1`。完成回報後停：改了什麼、刪了什麼、文件改了哪幾節、受影響的 `T` 案例與測試結果、未驗證項目、未追蹤的檔案。
