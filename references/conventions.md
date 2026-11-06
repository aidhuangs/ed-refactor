# Garmin 慣例

用途：補參考架構沒有定義的寫法。參考架構有不同寫法時照參考架構，並記入 04 第 9 節。名稱與版本以參考架構為準，下文只是 gerberbomWeb 的寫法。

## 後端

### 稽核紀錄

- 每一個 Controller 的 mapping method 都加 `@ServicesAuditLog`（`com.garmin.common.logging.aop`），放在 mapping annotation 的上一行，沒有例外。
- `pom.xml` 有 `com.garmin.common.spring:spring-boot-ext-starter-audit-logger-tracer`；`application.yaml` 有 `project.name: <專案名稱>`。
- 05 列了業務 key 時，在 Controller 拿到 Service 結果後呼叫 `AuditLoggerDataCollector.add(key, String.valueOf(value))`。只在 Controller 呼叫，不記錄密碼、token、個資。

### 分層

套件：`config`、`controller`、`service`、`mapper/<資料來源>`、`model/request`（`*Req`）、`model/response`（`*Resp`、`*Row`、enum）、`model/entity`（`*Record`）、`exception`、`i18n`、`filter`、`util`。SQL 放在 `resources/mapper/<資料來源>/*.xml`。

- Controller 只做：取得登入者、組 `*Req`、記錄關鍵輸入、呼叫一個 Service method、決定 HTTP status。不驗證業務規則、不呼叫 mapper、不 catch 業務例外。參數設 `required = false`，必填由 Service 驗證以回傳 i18n 訊息。
- 主 Service 一個流程一個 public method，用編號註解串流程。驗證抽成 private method。權限檢查放 Service。次要動作（寄信等）失敗不影響主結果時，catch 後記 log，以狀態欄位回傳。
- 單一職責 Service：persistence、parser、report、mail、查詢各自一個類別。
- 需要交易的寫入放 `*PersistenceService`。多個資料來源時 `@Transactional(transactionManager = XxxDataSourceConfig.TRANSACTION_MANAGER, rollbackFor = Exception.class)`。每步失敗記錄業務 key 與 root cause 後原樣 rethrow。程序內有 COMMIT 或交易邊界與舊版不同時，記成 `D`。
- 依賴注入一律 `@RequiredArgsConstructor` + `private final`，不用 field `@Autowired`，不手寫 constructor。log 用 `@Slf4j`。
- API 前綴 `/api`，資源用複數、kebab-case。每個 Controller 加 `@Tag`。新 API 使用具名欄位，不沿用舊版位置參數。

### 錯誤回應

- 業務錯誤一律繼承 `BusinessException(code, messageKey, args, details)`；共用 `UnauthorizedException` 401、`ForbiddenException` 403、`ResourceNotFoundException` 404。
- `GlobalExceptionHandler`：`Exception` 回 500 與 `error.internal`，不回 `ex.getMessage()`；`BusinessException` 記 warn 後回 i18n 訊息與 details；缺參數、型別錯誤、上傳過大回 400。
- 未知路徑：`/api/**` 回 404 JSON，其他路徑導回首頁。純 API 一律 404 JSON。
- 格式：`{ success, code, message, error, timestamp, details }`。

### i18n

- 每個語系一個 `messages*.properties`，key 一致。`spring.messages.fallback-to-system-locale: false`。
- 語系由 `Accept-Language` 決定，bean 名稱 `localeResolver`。
- Key 命名 `error.<領域>.<原因>`；非錯誤訊息 `<領域>.<狀態>`。參數用 `MessageFormat` 的 `{0}`；數字參數先轉字串，避免出現千分位；單引號寫成 `''`。

### MyBatis

- Mapper 加 `@Mapper`，每個參數加 `@Param`。SQL 只寫在 XML。
- 只用 `#{}`；可能為 null 的參數加 `jdbcType`。`${}` 只能用在程式內常數，並在 XML 註解說明。
- 關鍵字、table、欄位大寫並帶 schema；alias 用雙引號 camelCase 對應 response。
- 程序用 `statementType="CALLABLE"`。批次寫入每 500 筆一段（Oracle 用 `INSERT ALL` 或 `UNION ALL` 子查詢），避免超過 bind 參數上限。

### 設定與風格

- 專案設定集中在 `@ConfigurationProperties` record。上限、寄件者、收件人、環境名稱放設定檔，不寫死。
- 4 格縮排；import 分組且不用萬用字元；Javadoc 與 log 用英文；log 用 `{}` placeholder。
- 業務 class 的 Javadoc 註明對應的舊 action。
- Request、Response 優先用 record；實作 `Serializable` 的 class 宣告 `serialVersionUID`。

### 測試必測

- 每個驗證失敗分支丟出正確例外與 key。
- 驗證失敗不寫入（`verify(mapper, never())`）；程序呼叫次數（`times(1)`）。
- 次要動作失敗仍回傳主結果；權限不足回 403。
- `GlobalExceptionHandler` 的 status、訊息與語系 fallback；`MessageResolver` 的各語系與未知 key。
- Service 測試不啟動 Spring context，mapper 用 mock。

## 前端

- 型別：每個 API 的 request、response 一個 interface，註明對應 API；可能為 null 的欄位標 `| null`；後端 enum 對應 union type。
- API client：`baseURL` 為 `/<context path>/api/`，帶 `Accept-Language`；錯誤統一轉成 `ApiError`，優先顯示後端的 `message` 與 `details`；逾時標成「完成狀態未知」，不自動重送。
- Component 只透過 `services/<專案>Service.ts` 呼叫 API，不直接用 axios。
- 初始化：AppContext 同時載入多個初始資料時用 `Promise.allSettled`，單一失敗不讓整頁空白。
- 版面：MainLayout 有系統名稱、環境標籤、語系、使用者選單、登出；登出網址讀環境變數。每頁是 page-header、query-form-card、result-table-card。
- 表單：送出中整個 Form disabled、按鈕 loading；必填用 `Form.Item required`。
- 表格：`size="small"`、`bordered`、設 `scroll` 與每欄 `width`、數字靠右、每欄 `sorter`、前端分頁。`rowKey` 用唯一值，沒有時組合多欄，不用陣列 index。
- 回饋：訊息用 `message.useMessage()`；錯誤用 `Alert type="error"` 並列出 details；需要使用者決定的動作（刪除、覆蓋）用 `Modal.confirm`；不假造後端進度；權限不足頁用 `Result status="403"`。
- i18n：畫面文字一律 `t('...')`；非預設語系檔宣告成預設語系的型別，讓 TypeScript 檢查 key 齊全。
- 風格依參考架構的 prettier 與 ESLint；`lint` 必須零警告。只匯入型別時用 `import type`。每頁自己的 CSS，class 以頁面容器為前綴。
