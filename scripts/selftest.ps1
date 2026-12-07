<#
.SYNOPSIS
  三支腳本的自我測試。修改腳本後執行。在暫存目錄建立假的舊系統與新專案，確認該過的過、該擋的擋。
  不讀寫任何真實專案。全部通過時 exit code 為 0。
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File selftest.ps1
  pwsh -File selftest.ps1
#>
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$shell = (Get-Process -Id $PID).Path
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("ed-refactor-selftest-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$script:bad = 0
$enc = New-Object Text.UTF8Encoding($false)
function W([string]$path, [string]$text) {
    $dir = Split-Path $path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
    [IO.File]::WriteAllText($path, $text, $enc)
}
function Run([string]$script, [string[]]$a) {
    $out = & $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here $script) @a 2>&1 | Out-String
    [pscustomobject]@{ Out = $out; Code = $LASTEXITCODE }
}
function Check([string]$name, [bool]$ok) {
    if ($ok) { Write-Host "ok    $name" -ForegroundColor Green } else { Write-Host "NG    $name" -ForegroundColor Red; $script:bad++ }
}

try {
    # ---------- 假的舊系統 ----------
    $L = Join-Path $tmp 'legacy'
    W "$L\src\main\resources\struts.xml" @'
<struts>
  <include file="struts-common.xml"/>
  <package name="p" namespace="/app" extends="struts-default">
    <action name="OrderInit" class="orderAction" method="init"><result>Order.jsp</result></action>
    <!-- <action name="Dead" class="orderAction" method="dead"/> -->
    <action name="OrderSave" class="orderAction" method="save">
      <result name="success" type="freemarker">templates/Msg.ftl</result>
    </action>
  </package>
</struts>
'@
    W "$L\src\main\resources\applicationContext.xml" '<beans><bean id="orderAction" class="demo.OrderAction"/><bean id="sharedBO" class="com.acme.shared.SharedBOImpl"/></beans>'
    W "$L\src\main\webapp\WEB-INF\web.xml" @'
<web-app>
  <filter><filter-name>auth</filter-name><filter-class>demo.AuthFilter</filter-class></filter>
  <filter-mapping><filter-name>auth</filter-name><url-pattern>/*</url-pattern></filter-mapping>
  <servlet><servlet-name>report</servlet-name><servlet-class>demo.ReportServlet</servlet-class></servlet>
  <servlet><servlet-name>action</servlet-name><servlet-class>org.apache.struts.action.ActionServlet</servlet-class></servlet>
  <servlet-mapping><servlet-name>report</servlet-name><url-pattern>/report/*</url-pattern></servlet-mapping>
  <servlet-mapping><servlet-name>action</servlet-name><url-pattern>*.do</url-pattern></servlet-mapping>
</web-app>
'@
    W "$L\src\main\webapp\WEB-INF\struts-config.xml" '<struts-config><action-mappings><action path="/login" type="demo.LoginAction" parameter="method"><forward name="ok" path="/home.jsp"/></action></action-mappings></struts-config>'
    W "$L\src\main\java\demo\OrderAction.java" @'
package demo;
public class OrderAction {
    private String password = "abc123secret";
    public String doSave() {
        session.setAttribute("USER_ID", id);
        String sql = "select * from t where a = " + a;
        String call = "begin pkg.do_it(?); end;";
        return "success";
    }
}
'@
    W "$L\src\main\webapp\Order.jsp" @'
<html><body>
<html:form action="/login">
<script>
  var a = { url: "OrderSave.action" };
  // var b = { url: "Old.action" };
  window.open('/app/Ghost.action?id=1');
  this.action = 1;
</script>
</body></html>
'@
    $names = Run 'scan-legacy.ps1' @('-Legacy', $L, '-NamesOnly')
    $d = @($names.Out -split "`r?`n" | Where-Object { $_ -match "^D`t" } | ForEach-Object { ($_ -split "`t")[1] })
    $r = @($names.Out -split "`r?`n" | Where-Object { $_ -match "^R`t" } | ForEach-Object { ($_ -split "`t")[1] })
    Check 'scan: 宣告 5 個入口（註解掉的不算）' ($d.Count -eq 5 -and $d -contains 'OrderInit' -and $d -contains 'OrderSave' -and $d -contains 'login' -and $d -contains '/report/*' -and $d -notcontains 'Dead')
    Check 'scan: 未宣告引用只有 Ghost（註解與 JS 屬性不算）' ($r.Count -eq 1 -and $r[0] -eq 'Ghost')
    $md = Join-Path $tmp 'scan.md'
    $scan = Run 'scan-legacy.ps1' @('-Legacy', $L, '-Out', $md)
    $text = if (Test-Path $md) { [IO.File]::ReadAllText($md) } else { '' }
    Check 'scan: 輸出共用 jar、session key、程序與 bean 對應' ($scan.Code -eq 0 -and $text -match 'struts-common\.xml.*否' -and $text -match 'com\.acme\.shared\.SharedBOImpl' -and $text -match 'USER_ID' -and $text -match 'pkg\.do_it' -and $text -match 'orderAction → demo\.OrderAction')
    Check 'scan: 只列憑證位置，不輸出值' ($text -match 'OrderAction\.java:3' -and $text -notmatch 'abc123secret')
    Check 'scan: 不能寫進舊系統目錄' ((Run 'scan-legacy.ps1' @('-Legacy', $L, '-Out', "$L\x.md")).Code -eq 1 -and -not (Test-Path "$L\x.md"))

    # ---------- 合格的新專案 ----------
    $G = Join-Path $tmp 'good'
    $D = "$G\docs\modernization"
    W "$D\README.md" "# 索引`n`n## 階段狀態`n`n| 階段 | 狀態 |`n|---|---|`n| 文件 | 待確認 |`n`n見 09-decisions-and-open-items.md`n"
    W "$D\00-project-parameters.md" "# 00`n`n## 1. 參數表`n`n| # | 參數 | 值 |`n|---|---|---|`n| D10 | Replicas | 2 |`n`n## 2. 待確認參數清單`n`n| A3 | groupId |`n"
    W "$D\01-legacy-architecture.md" @'
# 01

## 1. 系統定位

- 內部使用者

## 5. 資料存取

### 資料庫

| jdbc/dsX | 未呼叫 |

### 使用中的表

| 名稱 | 用途 |
|---|---|
| `aa` | 主檔。讀 `col_a` 與 `col_b` |

### 各功能使用的表

| 功能 | 資料庫 | 物件 | 讀寫 | 用途 |
|---|---|---|---|---|
| F01 | Orbit | `aa`、`bb` | 讀 | 主檔與明細。讀 `col_a` |

### 表之間的關係

無
'@
    W "$D\02-legacy-function-inventory.md" @'
# 02

## 1. 模組

| 模組 |
|---|
| M0 |

## 3. 功能

| F01 | 查詢 |

## 7. 業務邏輯流程

### F01 查詢

```mermaid
flowchart TD
  a[按查詢] --> b[顯示結果]
```

## 8. 程序

| F01 | 無 | Java 不讀回傳 |
'@
    W "$D\03-legacy-api-inventory.md" "# 03`n`n## 2. 入口總表`n`n| ID | URL |`n|---|---|`n| L01 | /app/OrderInit.action |`n| L02 | /app/OrderSave.action |`n| L03 | /login.do、/report/*、*.do |`n`n### L01 OrderInit`n`n- 頁面`n`n### L02 OrderSave`n`n- 寫入`n`n### L03 login`n`n- 登入`n`n## 7. 失效 URL`n`n- Ghost.action`n"
    W "$D\04-target-architecture.md" @'
# 04

## 2. 架構圖

```mermaid
flowchart LR
  Browser --> Controller
```

## 7. 部署

- replicas 取自參數 D10，見 Q01
'@
    W "$D\05-rest-api-specification.md" @'
# 05

## 2. API 清單

| ID | method | URL | 用途 |
|---|---|---|---|
| N01 | GET | `/api/orders` | 查詢 |
| N02 | POST | `/api/orders` | 新增 |

## 5. 逐一規格

### N01 GET `/api/orders`

| 編號 | 類別 | 情境 |
|---|---|---|
| T01 | 正常 | 有資料 |
| T02 | 錯誤 | 參數錯誤回 400 |

### N02 POST `/api/orders`

| 編號 | 類別 | 情境 |
|---|---|---|
| T03 | 正常 | 寫入一筆 |
| T04 | 錯誤 | 驗證失敗 |
| T05 | 副作用 | 失敗時整批回滾 |
'@
    W "$D\06-api-migration-mapping.md" "# 06`n`n## 2. 對照`n`n| 舊 | 新 |`n|---|---|`n| L01 | N01 |`n| L02 | N02 |`n| L03 | 不遷移 |`n`n## 5. D 表`n`n| 編號 | 主題 |`n|---|---|`n| D01 | 交易 |`n`n## 6. Q 表`n`n| 編號 | 問題 |`n|---|---|`n| Q01 | 副本數 |`n"
    W "$D\07-migration-roadmap.md" "# 07`n`n## 2. 切換策略`n`n- 一次切換，見 D01。副本數 {{D10}}`n`n## 3. Phase 1`n`n- N01、N02`n"
    W "$D\08-backend-assumptions.md" "# 08`n`n## 4. 無法在本機驗證`n`n| U01 | T05 需要資料庫 |`n"
    W "$D\09-decisions-and-open-items.md" "# 09`n`n## 1. 仍待確認`n`n| A3 | groupId | 未定 | 使用者 |`n| Q01 | 副本數 | 未答 | 使用者 |`n| U01 | 需要資料庫 | 未驗證 | 開發者 |`n`n## 2. 建議`n`n| D01 | 單一交易 | 待使用者確認 |`n`n## 3. 已答覆`n`n| Q01 | 未答 | |`n"
    W "$G\src\main\java\demo\controller\OrderController.java" @'
package demo.controller;
@RestController
@RequestMapping("/api/orders")
@RequiredArgsConstructor
public class OrderController {
    private final OrderService orderService;

    @ServicesAuditLog
    @GetMapping
    public List<OrderRow> search() { return orderService.search(); }

    @ServicesAuditLog
    @PostMapping(consumes = "application/json")
    public OrderRow create(@RequestBody OrderReq req) { return orderService.create(req); }
}
'@
    W "$G\src\main\java\demo\exception\BusinessException.java" "package demo.exception;`npublic class BusinessException extends RuntimeException { }`n"
    W "$G\src\main\java\demo\exception\GlobalExceptionHandler.java" @'
package demo.exception;
@RestControllerAdvice
public class GlobalExceptionHandler {
    @ExceptionHandler(BusinessException.class)
    public ResponseEntity<Object> biz(BusinessException ex) {
        return body(resolve(ex.getMessage()));
    }
    @ExceptionHandler(Exception.class)
    public ResponseEntity<Object> all(Exception ex) {
        log.error("failed. reason={}",
                ex.getMessage());
        return body("error.internal");
    }
}
'@
    W "$G\src\main\java\demo\service\OrderService.java" "package demo.service;`npublic class OrderService {`n    void f(String[] tokens) { for (String token : tokens) { } }`n}`n"
    W "$G\src\main\resources\mapper\OrderMapper.xml" "<mapper namespace=`"demo.OrderMapper`">`n  <select id=`"search`">SELECT A FROM T WHERE B = #{b}</select>`n</mapper>`n"
    W "$G\src\main\resources\logback.xml" "<configuration><property name=`"N`" value=`"`${NODE:-x}`"/></configuration>`n"
    W "$G\src\main\resources\messages.properties" "error.internal=Error`n"
    W "$G\src\main\resources\messages_zh_TW.properties" "error.internal=錯誤`n"
    W "$G\src\main\resources\application.yaml" "spring:`n  datasource:`n    password: `${DB_PWD}`n"
    W "$G\src\test\java\demo\OrderServiceTest.java" "// T01 T02 T03 T04`nclass OrderServiceTest { }`n"
    W "$G\frontend\src\services\api.ts" "import axios from 'axios'`nexport const api = axios.create({})`nexport const search = () => api.get('/orders')`n"
    W "$G\frontend\src\utils\err.ts" "import axios from 'axios'`nexport const is401 = (e: unknown) => axios.isAxiosError(e)`n"
    $r1 = Run 'verify-docs.ps1' @('-Root', $G, '-Legacy', $L)
    Check 'verify-docs: 合格的文件通過' ($r1.Code -eq 0 -and $r1.Out -notmatch 'FAIL')
    Check 'verify-docs: 用途欄的程式碼不算多個物件' ($r1.Out -match '01 的表一物一列')
    Check 'verify-docs: 參數 D10 不被當成未定義的決策' ($r1.Out -match 'Q、D、S 編號都在 06 定義')
    $r2 = Run 'verify-impl.ps1' @('-Root', $G, '-ReferenceName', 'refProject')
    Check 'verify-impl: 合格的專案通過' ($r2.Code -eq 0 -and $r2.Out -notmatch 'FAIL')
    Check 'verify-impl: 只列在 08 的案例給 WARN' ($r2.Out -match 'WARN.*T05')

    # ---------- 不合格的新專案 ----------
    $B = Join-Path $tmp 'bad'
    Copy-Item $G $B -Recurse
    $D = "$B\docs\modernization"
    W "$D\README.md" "# 索引`n"
    W "$D\01-legacy-architecture.md" @'
# 01

## 1. 系統定位

- password=hunter2x

### 使用中的表

| `aa`、`bb` | 查詢 |

```mermaid
flowchart TD
  call --> next
```
'@
    W "$D\02-legacy-function-inventory.md" "# 02`n`n## 5. 統計`n`n只有一句話。`n"
    W "$D\03-legacy-api-inventory.md" "# 03`n`n| L01 | /app/OrderInit.action |`n| L02 | 儲存 |`n`n### L01 OrderInit`n`n### L02 儲存`n"
    W "$D\04-target-architecture.md" "# 04`n`n## 7. 部署`n`n- 見 Q09`n"
    W "$D\05-rest-api-specification.md" "# 05`n`n| N01 | GET | ``/api/orders`` |`n| N02 | POST | ``/api/orders`` |`n`n### N01 GET ``/api/orders```n`n| T01 | 正常 |`n| T01 | 錯誤 |`n`n### N02 POST ``/api/orders```n`n| T03 | 正常 |`n| T04 | 錯誤 |`n"
    W "$D\06-api-migration-mapping.md" "# 06`n`n| L01 | N01 |`n| 無 | N02 |`n"
    W "$D\07-migration-roadmap.md" "# 07`n`n## 3. Phase 1`n`n- N01`n"
    W "$D\08-backend-assumptions.md" "# 08`n`n## 4. 無法在本機驗證`n`n- 無`n"
    W "$B\src\main\java\demo\controller\OrderController.java" @'
package demo.controller;
@RestController
@RequestMapping("/api/orders")
public class OrderController {
    @Autowired
    private OrderMapper orderMapper;

    @GetMapping
    public List<OrderRow> search() { return orderMapper.search(); }

    @ServicesAuditLog
    @GetMapping("/extra")
    public String extra() { try { return "x"; } catch (RuntimeException e) { return e.getMessage(); } }
}
'@
    W "$B\src\main\java\demo\service\OrderService.java" "package demo.service;`npublic class OrderService {`n    private String password = `"hunter2x`";`n    String ref = `"refProject`";`n}`n"
    W "$B\src\main\resources\mapper\OrderMapper.xml" "<mapper namespace=`"demo.OrderMapper`">`n  <select id=`"search`">SELECT A FROM T WHERE B = '`${b}'</select>`n</mapper>`n"
    W "$B\src\main\resources\messages_zh_TW.properties" "error.other=錯誤`n"
    W "$B\src\main\resources\application.yaml" "spring:`n  datasource:`n    password: `"hunter2x`"`n"
    W "$B\src\test\java\demo\OrderServiceTest.java" "// T01`nclass OrderServiceTest { }`n"
    W "$B\frontend\src\pages\Order.tsx" "import axios from 'axios'`nimport { rows } from './mockData'`nexport const load = () => axios.get('/api/orders')`n"
    $r3 = Run 'verify-docs.ps1' @('-Root', $B, '-Legacy', $L)
    foreach ($k in '未出現在 06', '未出現在 07', '沒有定義的編號', '只有摘要', '帳密', '編號重複', '行為案例不足', '階段狀態', '切換策略', '沒有寫進 03', '沒有業務流程圖', '沒有資料庫清單', '沒有表關係', '沒有程序與回傳值', '沒有整體架構圖', '沒有連到 09', '保留字', '多個物件') {
        Check "verify-docs: 擋下「$k」" ($r3.Code -eq 1 -and $r3.Out -match "FAIL[^`n]*$([regex]::Escape($k))")
    }
    $r4 = Run 'verify-impl.ps1' @('-Root', $B, '-ReferenceName', 'refProject')
    foreach ($k in '缺少 @ServicesAuditLog', '使用 @Autowired', '持有 Mapper', '字串拼接', '例外原文', '語系檔 key', '帳密', '參考專案名稱', 'axios 發請求', '假資料', '05 沒有的端點', '行為案例沒有測試') {
        Check "verify-impl: 擋下「$k」" ($r4.Code -eq 1 -and $r4.Out -match "FAIL[^`n]*$([regex]::Escape($k))")
    }
    Check 'verify-impl: 輸出不含憑證的值' ($r4.Out -notmatch 'hunter2x')
    Check 'verify-impl: -NoAuditLog 略過稽核檢查' ((Run 'verify-impl.ps1' @('-Root', $B, '-NoAuditLog')).Out -notmatch 'FAIL[^`n]*缺少 @ServicesAuditLog')
}
finally {
    if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp }
}

Write-Host ''
if ($script:bad -gt 0) { Write-Host "自我測試有 $($script:bad) 項不符" -ForegroundColor Red; exit 1 }
Write-Host '自我測試全部通過' -ForegroundColor Green
exit 0
