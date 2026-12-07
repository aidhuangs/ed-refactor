# 專案參數

用途：文件階段整理進 `docs/modernization/00-project-parameters.md`。實作只用這份已確認的值。

## 整理規則

1. 值依序從使用者訊息、舊系統設定（`web.xml`、`context.xml`、`applicationContext*.xml`、`struts*.xml`、舊 `Jenkinsfile`、`deployment.yaml`、properties）與參考架構找。
2. 使用者明說的標 `已確認`。從舊系統或參考架構讀到的標 `推定`，附檔案與行號。找不到的標 `待確認`，值留空並列查過的位置。
3. 參考架構的專案專屬值（名稱、namespace、Vault 路徑、domain、secret）不能當成本專案的值，最多列為格式範例。
4. 不記錄密碼、token、私鑰；只記鍵名、路徑或 secret 名稱。
5. 純 API 專案的前端參數值寫「不適用」。
6. 文件階段不為參數停下來。待確認的參數在實作前與 `Q`、`D` 一起列給使用者。
7. 各環境不同的參數（B5、C2、D2、D3、D5）整理成 00 第 4 節的環境矩陣，一個環境一列。每一格都要有自己的來源；不能因為別的環境或參考專案是某個值就填同一個。

## A. 基本資訊

| # | 參數 | 必要性 | 用在哪裡 |
|---|---|---|---|
| A1 | 專案名稱（artifactId、war 名稱） | 必要 | `pom.xml`、`spring.application.name`、`project.name`、`WAR_FILE_NAME` |
| A2 | 系統顯示名稱 | 有畫面時必要 | MainLayout 標題、`<title>` |
| A3 | Maven groupId | 必要 | `pom.xml` |
| A4 | Java base package | 必要 | 所有 Java 檔 |
| A5 | Context path | 必要 | `server.servlet.context-path`、Vite `base`、Router `basename`、api baseURL、Ingress path |
| A6 | 專案類型：Web 畫面加 API，或純 API | 必要 | 問答第 4 題的答案 |
| A7 | Git repository | 可延後 | README、Sonar |
| A8 | 打包方式（war 或 jar） | 必要 | `pom.xml`、`ServletInitializer`、Dockerfile |
| A9 | Java 與 Spring Boot 版本 | 必要 | 取自參考架構 |
| A10 | 共用套件（登入、稽核、共用 DAO 等）在 A9 版本下可用的版本 | 必要 | `pom.xml`。查不到相容版本時標 `待確認`，不自己寫替代品 |

## B. 資料來源與憑證

| # | 參數 | 必要性 | 用在哪裡 |
|---|---|---|---|
| B1 | 資料來源清單（名稱、用途、舊 JNDI 名稱、主要的是哪一個） | 有資料庫時必要 | `XxxDataSourceConfig`、`mapper/<ds>`、`spring.datasource.<ds>` |
| B2 | Config Server config name | 必要 | `spring.cloud.config.name` |
| B3 | Vault backend 與 default-context | 必要 | `spring.cloud.vault.kv.*` |
| B4 | cred-mgmt applicationname、secretname | K8s 部署時必要 | `deployment.yaml` |
| B5 | 各環境 DB 連線設定檔 | K8s 部署時必要 | `Jenkinsfile` |
| B6 | 測試用 DB 或環境名稱 | 可延後 | 07 對照驗證 |
| B7 | 會呼叫的程序、函式、sequence | 必要 | Mapper XML |

## C. 認證與權限

| # | 參數 | 必要性 | 用在哪裡 |
|---|---|---|---|
| C1 | 認證方式（Passport、其他、純 API 的服務間驗證） | 必要 | `pom.xml`、`PassportClientConfig` |
| C2 | Passport authUrl（各環境） | 使用 Passport 時必要 | `passport.authUrl` |
| C3 | 不需登入的公開路徑 | 使用 Passport 時必要 | `passport.publicUrl` |
| C4 | 權限與選單來源 | 必要 | 選單、403 判斷 |
| C5 | 登出 URL | 有畫面時必要 | 前端環境變數 |
| C6 | 是否需要 OU 選擇與預設規則 | 有畫面時必要 | MainLayout |

## D. 部署

| # | 參數 | 必要性 | 用在哪裡 |
|---|---|---|---|
| D1 | `SERVICE_NAME` | 必要 | `Jenkinsfile`、image、Sonar |
| D2 | 各環境 K8s namespace（DEV、TEST、STAGE、PROD） | 必要 | `*_NAME_SPACE`、`deployment.yaml` |
| D3 | 各環境 domain | 必要 | `*_DOMAIN_NAME`、Ingress host |
| D4 | `TEAM_NAME` | 必要 | labels、Sonar |
| D5 | 各環境 kube context、cluster config | 必要 | `Jenkinsfile` |
| D6 | Jenkins `CREDENTIALS_ID` | 必要 | `Jenkinsfile` |
| D7 | PROD 部署核准人 | 必要 | `Jenkinsfile` |
| D8 | `VERACODE_APPLICATION_NAME` | 可延後 | `Jenkinsfile` |
| D9 | Base image、Tomcat、JDK 版本 | 必要 | `Jenkinsfile`、Dockerfile |
| D10 | Replicas | 可延後 | `deployment.yaml` |
| D11 | Log topic | 可延後 | `deployment.yaml` |
| D12 | APM tier name | 可延後 | JVM 參數 |
| D13 | Health check URL | 必要 | probe |
| D14 | Ingress timeout、body size 等特殊需求 | 可延後 | Ingress annotations |

## E. 功能設定

| # | 參數 | 必要性 | 用在哪裡 |
|---|---|---|---|
| E1 | 是否寄信；SMTP host、寄件者 | 有寄信時必要 | `spring.mail.*` |
| E2 | 錯誤通知信的收件人 | 舊版有時必要 | 設定檔 |
| E3 | 上傳的單檔、總大小、檔案數上限 | 有上傳時必要 | `spring.servlet.multipart.*` |
| E4 | 報表或匯出格式 | 有報表時必要 | report service |
| E5 | 支援語系 | 必要 | 語系檔、前端 locales |
| E6 | 環境標示的來源 | 有畫面時必要 | MainLayout |
| E7 | 排程、背景工作、非同步需求 | 必要（確認有或無） | 架構 |
| E8 | 對外呼叫的其他系統或 API | 必要（確認有或無） | client config |

## F. 驗收

| # | 參數 | 必要性 | 用在哪裡 |
|---|---|---|---|
| F1 | 驗收環境與測試資料 | 可延後 | 07 完成條件 |
| F2 | 驗收負責人與標準 | 可延後 | README |
