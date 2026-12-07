<#
.SYNOPSIS
  檢查實作是否符合 ed-refactor 的硬規則。實作完成回報前執行。只讀，不修改任何檔案。
.PARAMETER Root
  新程式目錄。
.PARAMETER ReferenceName
  參考專案的專屬名稱（專案名、namespace、Vault 路徑、domain 等），新程式不應再出現。
.PARAMETER ApiOnly
  純 API 專案，略過前端檢查。
.PARAMETER NoAuditLog
  參考架構沒有使用 @ServicesAuditLog 時加上，略過第 1 項。
.EXAMPLE
  pwsh -File verify-impl.ps1 -Root C:\github\newProject -ReferenceName gerberbomWeb,gerberbomweb
#>
param(
    [Parameter(Mandatory = $true)][string]$Root,
    [string[]]$ReferenceName = @(),
    [switch]$ApiOnly,
    [switch]$NoAuditLog
)

$script:fail = 0
function Pass([string]$m) { Write-Host "PASS  $m" -ForegroundColor Green }
function Fail([string]$m, [string[]]$items) {
    Write-Host "FAIL  $m" -ForegroundColor Red
    $items | Select-Object -First 30 | ForEach-Object { Write-Host "      $_" }
    if (@($items).Count -gt 30) { Write-Host "      …另有 $(@($items).Count - 30) 項" }
    $script:fail++
}
function Warn([string]$m, [string[]]$items) {
    Write-Host "WARN  $m" -ForegroundColor Yellow
    $items | Select-Object -First 30 | ForEach-Object { Write-Host "      $_" }
    if (@($items).Count -gt 30) { Write-Host "      …另有 $(@($items).Count - 30) 項" }
}
if (-not (Test-Path $Root -PathType Container)) { Fail "找不到 Root：$Root" @(); exit 1 }
$Root = (Resolve-Path $Root).Path.TrimEnd('\')
function Files([string]$sub, [string[]]$include) {
    $p = Join-Path $Root $sub
    if (-not (Test-Path $p)) { return @() }
    @(Get-ChildItem -Recurse -File $p -Include $include |
        Where-Object { $_.FullName -notmatch '\\(node_modules|target|dist|build|\.git)\\' })
}
function Rel([string]$p) { $p.Substring($Root.Length + 1) }
function Hits($files, [string]$pattern) {
    @($files | Select-String -Pattern $pattern | ForEach-Object { "$(Rel $_.Path):$($_.LineNumber): $($_.Line.Trim())" })
}
# 位置加上去掉值的內容，避免把憑證印到畫面與對話
function MaskedHits($files, [string]$pattern) {
    @($files | Select-String -Pattern $pattern | ForEach-Object {
            "$(Rel $_.Path):$($_.LineNumber): $(($_.Line.Trim() -replace '([:=]\s*).*$', '$1<已遮蔽>'))" })
}

$java = Files 'src\main\java' '*.java'
$res = Files 'src\main\resources' '*'
if ($java.Count -eq 0) { Fail '找不到 src\main\java，Root 是否正確？' @(); exit 1 }
$src = @{}
foreach ($f in $java) { $src[$f.FullName] = [IO.File]::ReadAllText($f.FullName) }
$controllers = @($java | Where-Object { $src[$_.FullName] -match '@RestController\b' })
$advice = @($java | Where-Object { $src[$_.FullName] -match '@(RestControllerAdvice|ControllerAdvice)\b' })

# 1. 每個 mapping method 都有 @ServicesAuditLog
if ($NoAuditLog) { Warn '已加 -NoAuditLog，略過 @ServicesAuditLog 檢查（參考架構沒有使用時才可略過）' @() }
else {
    $bad = @()
    foreach ($f in $controllers) {
        $lines = @(Get-Content $f.FullName -Encoding UTF8)
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -notmatch '^\s*@(Get|Post|Put|Delete|Patch)Mapping\b') { continue }
            $found = $false
            for ($j = $i - 1; $j -ge 0; $j--) {
                $l = $lines[$j].Trim()
                if ($l -match '@ServicesAuditLog\b') { $found = $true; break }
                if ($l -eq '' -or ($l -match '[;{}]\s*$' -and $l -notmatch '^@')) { break }
            }
            if (-not $found) {
                for ($j = $i + 1; $j -lt $lines.Count; $j++) {
                    $l = $lines[$j].Trim()
                    if ($l -match '@ServicesAuditLog\b') { $found = $true; break }
                    if ($l -match '^(public|private|protected)\b') { break }
                }
            }
            if (-not $found) { $bad += "$(Rel $f.FullName):$($i + 1): $($lines[$i].Trim())" }
        }
    }
    if ($controllers.Count -eq 0) { Warn '找不到 @RestController' @() }
    elseif ($bad.Count) { Fail '缺少 @ServicesAuditLog 的 mapping method' $bad }
    else { Pass "$($controllers.Count) 個 Controller 的 mapping method 都有 @ServicesAuditLog" }
}

# 2. 不用 field @Autowired
$h = @(Hits $java '@Autowired')
if ($h.Count) { Fail '使用 @Autowired，改用 @RequiredArgsConstructor + private final' $h } else { Pass '沒有 @Autowired' }

# 3. Controller 不直接使用 mapper
$h = @(Hits $controllers '\b\w+Mapper\b\s+\w+\s*[;=]')
if ($h.Count) { Fail 'Controller 直接持有 Mapper' $h } else { Pass 'Controller 沒有直接使用 Mapper' }

# 4. MyBatis Mapper XML 不用 ${}；程式內常數須在同一行或上一行註解寫「常數」或 constant
$xml = @($res | Where-Object { $_.Extension -eq '.xml' -and [IO.File]::ReadAllText($_.FullName) -match '<mapper\b' })
$bad = @()
foreach ($f in $xml) {
    $lines = @(Get-Content $f.FullName -Encoding UTF8)
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -notmatch '\$\{') { continue }
        $prev = if ($i -gt 0) { $lines[$i - 1] } else { '' }
        if ($lines[$i] + $prev -match '<!--.*(常數|constant)') { continue }
        $bad += "$(Rel $f.FullName):$($i + 1): $($lines[$i].Trim())"
    }
}
if ($bad.Count) { Fail 'Mapper XML 使用 ${}（字串拼接）' $bad } else { Pass "$($xml.Count) 個 Mapper XML 沒有未說明的 `${}" }

# 5. 回應不帶例外原文。業務例外的 message 是 i18n key，不算原文
$biz = @{ 'BusinessException' = $true }
do {
    $added = $false
    foreach ($t in $src.Values) {
        foreach ($m in [regex]::Matches($t, '\bclass\s+(\w+)\s+extends\s+(\w+)')) {
            if ($biz.ContainsKey($m.Groups[2].Value) -and -not $biz.ContainsKey($m.Groups[1].Value)) { $biz[$m.Groups[1].Value] = $true; $added = $true }
        }
    }
} while ($added)
$bad = @()
foreach ($f in @($controllers + $advice | Sort-Object FullName -Unique)) {
    $lines = @(Get-Content $f.FullName -Encoding UTF8)
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $m = [regex]::Match($lines[$i], '(\w+)\.(getMessage|getLocalizedMessage)\(\)|printStackTrace')
        if (-not $m.Success) { continue }
        # 往回找到這個敘述的開頭，整個敘述是 log 呼叫就略過
        $stmt = $lines[$i]
        for ($j = $i - 1; $j -ge 0 -and $j -ge $i - 6; $j--) {
            if ($lines[$j].TrimEnd() -match '[;{}]$') { break }
            $stmt = $lines[$j] + $stmt
        }
        if ($stmt -match '\blog\.(error|warn|info|debug|trace)\(') { continue }
        $var = $m.Groups[1].Value
        $type = ''
        if ($var) {
            for ($j = $i; $j -ge 0 -and $j -ge $i - 80; $j--) {
                $d = [regex]::Match($lines[$j], "\b([A-Z]\w*)\s+$([regex]::Escape($var))\s*[,)]")
                if ($d.Success) { $type = $d.Groups[1].Value; break }
            }
        }
        if ($type -and $biz.ContainsKey($type)) { continue }
        $bad += "$(Rel $f.FullName):$($i + 1): $($lines[$i].Trim())"
    }
}
if ($bad.Count) { Fail 'Controller 或錯誤處理把例外原文帶出（只能寫在 log）' $bad } else { Pass '錯誤回應沒有例外原文' }

# 6. 多個資料來源時，@Transactional 指定 transactionManager
$ds = @($java | Where-Object { $_.Name -match 'DataSourceConfig\.java$' })
if ($ds.Count -gt 1) {
    $h = @(Hits $java '@Transactional\b' | Where-Object { $_ -notmatch 'transactionManager' })
    if ($h.Count) { Fail "有 $($ds.Count) 個資料來源，@Transactional 未指定 transactionManager" $h } else { Pass '@Transactional 都指定 transactionManager' }
} else { Pass '單一資料來源，免檢查 transactionManager' }

# 7. 後端語系檔 key 一致
$props = @($res | Where-Object { $_.Name -match '^messages.*\.properties$' })
if ($props.Count -lt 2) { Warn "只找到 $($props.Count) 個 messages*.properties" @() }
else {
    $keys = @{}
    foreach ($p in $props) {
        $keys[$p.Name] = @(Get-Content $p.FullName -Encoding UTF8 | Where-Object { $_ -match '^\s*[^#!\s]' } |
            ForEach-Object { ($_ -split '\s*[=:]\s*', 2)[0].Trim() } | Sort-Object -Unique)
    }
    $base = $props[0].Name
    $diff = @()
    foreach ($p in $props | Select-Object -Skip 1) {
        Compare-Object $keys[$base] $keys[$p.Name] | ForEach-Object {
            $only = if ($_.SideIndicator -eq '<=') { $base } else { $p.Name }
            $diff += "只在 ${only}: $($_.InputObject)"
        }
    }
    if ($diff.Count) { Fail '語系檔 key 不一致' $diff } else { Pass "$($props.Count) 個語系檔 key 一致" }
}

# 8. 沒有寫死的帳密或連線字串。只印位置與鍵名，不印值
$binary = '.png', '.jpg', '.jpeg', '.ico', '.gif', '.svg', '.jar', '.class', '.xls', '.xlsx', '.doc', '.docx', '.pdf', '.zip', '.woff', '.woff2', '.ttf'
$all = @((Files 'src' '*') + (Files 'frontend\src' '*') | Where-Object { $binary -notcontains $_.Extension })
$code = @($all | Where-Object { $_.Extension -in '.java', '.kt', '.ts', '.tsx', '.js', '.jsx' })
$cfg = @($all | Where-Object { $_.Extension -in '.yaml', '.yml', '.properties', '.xml', '.env', '.json' -and $_.Name -notmatch '^messages.*\.properties$' -and $_.FullName -notmatch '\\(locales|i18n)\\' })
$h = @(MaskedHits $code '(?i)\b\w*(password|passwd|pwd|secret)\w*\s*[:=]\s*["''][^"''$\{]{3,}["'']')
$h += @(MaskedHits $code '(?i)\b\w*(token|apikey|api_key)\w*\s*[:=]\s*["''][A-Za-z0-9+/_\-=\.]{16,}["'']')
$h += @(MaskedHits $cfg '(?i)^\s*(-\s*)?[\w.\-]*(password|passwd|pwd|secret|token)[\w.\-]*\s*[:=]\s*["'']?(?!\$\{|\{\{|<|\*{2,})[^\s"''#]')
$h += @($all | Select-String -Pattern 'jdbc:[a-z0-9]+:[^\s"''$]*@[\w.-]+[:/]' | ForEach-Object { "$(Rel $_.Path):$($_.LineNumber): <連線字串，已遮蔽>" })
if ($h.Count) { Fail '疑似寫死帳密或連線字串（改讀設定或 Vault；確定不是機敏值時在回報說明）' $h } else { Pass '沒有寫死的帳密或連線字串' }

# 9. 不沿用參考專案的專屬名稱
if ($ReferenceName.Count) {
    $ref = @(Get-ChildItem -Recurse -File $Root | Where-Object {
            $_.FullName -notmatch '\\(node_modules|target|dist|build|\.git|\.idea|docs)\\' -and $binary -notcontains $_.Extension })
    $h = @()
    foreach ($n in $ReferenceName) { $h += @(Hits $ref ([regex]::Escape($n))) }
    if ($h.Count) { Fail "仍出現參考專案名稱（$($ReferenceName -join ', ')）" $h } else { Pass '沒有參考專案的專屬名稱' }
} else { Warn '未提供 -ReferenceName，略過參考專案名稱檢查' @() }

# 10. 剩下的參數佔位符（要列在完成回報）
$deploy = @(Get-ChildItem -Recurse -File $Root -Include *.yaml, *.yml, *.properties, Jenkinsfile, Dockerfile, *.env |
    Where-Object { $_.FullName -notmatch '\\(node_modules|target|dist|\.git)\\' })
$h = @(Hits $deploy '\{\{[A-F]\d+\}\}')
if ($h.Count) { Warn '尚未填入的參數佔位符，需列在完成回報的未實作' $h } else { Pass '沒有剩下的參數佔位符' }

# 11. 前端
$feText = ''
if (-not $ApiOnly) {
    $fe = Files 'frontend\src' @('*.ts', '*.tsx')
    if ($fe.Count -eq 0) { Fail '找不到 frontend\src；純 API 專案請加 -ApiOnly' @() }
    else {
        # 只算真的發出請求的呼叫；axios.isAxiosError 這類型別判斷不算
        $h = @(Hits ($fe | Where-Object { $_.FullName -notmatch '\\services\\' }) '\baxios\s*(\.\s*(get|post|put|delete|patch|head|options|request|create)\s*)?[(<]')
        if ($h.Count) { Fail 'services 以外直接用 axios 發請求' $h } else { Pass '只有 services 用 axios 發請求' }
        $h = @(Hits $fe "from\s+['""][^'""]*(mock|fake|dummy)[^'""]*['""]" | Where-Object { $_ -notmatch '\.(test|spec)\.tsx?:' })
        if ($h.Count) { Fail '仍引用假資料檔' $h } else { Pass '頁面沒有引用假資料檔' }
        $feText = ($fe | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) -join "`n"
    }
}

# 12. 端點清單：前端有呼叫者（字面比對，只給 WARN）；與 05 一致
$endpoints = @()
foreach ($f in $controllers) {
    $lines = @(Get-Content $f.FullName -Encoding UTF8)
    $prefix = ''
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $l = $lines[$i]
        if ($l -match '^\s*@RequestMapping\b' -and -not $prefix) { $prefix = [regex]::Match($l, '"([^"]*)"').Groups[1].Value; continue }
        $m = [regex]::Match($l, '^\s*@(Get|Post|Put|Delete|Patch)Mapping\b')
        if (-not $m.Success) { continue }
        $path = ("$prefix/$([regex]::Match($l, '"(/[^"]*)"').Groups[1].Value)" -replace '//+', '/').TrimEnd('/')
        $endpoints += [pscustomobject]@{ Method = $m.Groups[1].Value.ToUpper(); Path = $path; Key = ($path -replace '\{[^}]*\}', '{}'); Where = "$(Rel $f.FullName):$($i + 1)" }
    }
}
if (-not $ApiOnly -and $feText) {
    $orphan = @()
    foreach ($e in $endpoints) {
        $seg = @(($e.Path -split '/') | Where-Object { $_ -and $_ -notmatch '^\{' -and $_ -ne 'api' })
        if ($seg.Count -and $feText -notmatch "/$([regex]::Escape($seg[-1]))(?![\w-])") { $orphan += "$($e.Where): $($e.Method) $($e.Path)" }
    }
    if ($orphan.Count) { Warn '前端找不到呼叫字面的端點。確認後刪除，或在 05 標成不提供並寫理由' $orphan } else { Pass '每個端點在前端都找得到呼叫字面' }
}

# 13. 05 的行為案例（T 編號）都有測試，或列在 08；程式的端點都寫在 05
$doc05 = Join-Path $Root 'docs\modernization\05-rest-api-specification.md'
$doc08 = Join-Path $Root 'docs\modernization\08-backend-assumptions.md'
if (Test-Path $doc05) {
    $t05 = Get-Content $doc05 -Raw -Encoding UTF8
    $n05 = $t05 -replace '\{[^}\s]*\}', '{}'
    $extra = @($endpoints | Where-Object { $n05 -notmatch "(?<![\w/-])$([regex]::Escape($_.Key))(?![\w/{-])" } | ForEach-Object { "$($_.Where): $($_.Method) $($_.Path)" })
    if ($extra.Count) { Fail '程式有、05 沒有的端點。範圍外的端點刪掉；確認要保留的先補進 05 與 06' $extra } else { Pass "$($endpoints.Count) 個端點都寫在 05" }
    $codeKeys = @($endpoints | ForEach-Object { "$($_.Method) $($_.Key)" })
    $todo = @([regex]::Matches($n05, '(?m)^\|\s*(N\d{2,})\s*\|\s*(GET|POST|PUT|PATCH|DELETE)\s*\|\s*`?(/[^`|\s]*)') | ForEach-Object {
            if ($codeKeys -notcontains "$($_.Groups[2].Value) $($_.Groups[3].Value.TrimEnd('/'))") { "$($_.Groups[1].Value) $($_.Groups[2].Value) $($_.Groups[3].Value)" } })
    if ($todo.Count) { Warn '05 有、程式沒有的 API。列入完成回報的未實作，或在 05 標成不提供' $todo }

    $cases = @([regex]::Matches($t05, '\bT\d{2,}\b') | ForEach-Object { $_.Value } | Sort-Object -Unique)
    if ($cases.Count -eq 0) { Warn '05 沒有行為案例（T 編號）。舊版文件可略過；新文件請依 docs-spec 補上' @() }
    else {
        $tests = @(Files 'src\test' '*') + @(Get-ChildItem -Recurse -File (Join-Path $Root 'frontend') -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -notmatch '\\(node_modules|dist|build)\\' -and ($_.Name -match '\.(test|spec)\.(ts|tsx|js|jsx)$' -or $_.FullName -match '\\(e2e|tests|__tests__)\\') })
        $testText = ($tests | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) -join "`n"
        $t08 = if (Test-Path $doc08) { Get-Content $doc08 -Raw -Encoding UTF8 } else { '' }
        $inTest = @($cases | Where-Object { $testText -match "\b$_\b" })
        $in08 = @($cases | Where-Object { $inTest -notcontains $_ -and $t08 -match "\b$_\b" })
        $none = @($cases | Where-Object { $inTest -notcontains $_ -and $in08 -notcontains $_ })
        if ($none.Count) { Fail "行為案例沒有測試，也沒有列在 08 的未驗證項目：$($none -join ', ')" @() }
        else { Pass "行為案例 $($cases.Count) 個：$($inTest.Count) 個有測試，$($in08.Count) 個列在 08" }
        if ($in08.Count) { Warn "只列在 08、沒有自動測試的行為案例，完成回報要逐一列為未驗證：$($in08 -join ', ')" @() }
    }
} else { Warn '找不到 docs\modernization\05-rest-api-specification.md，略過端點與行為案例檢查' @() }

# 14. 未追蹤的原始碼檔（漏提交會讓別人或 CI 編譯失敗）
if ((Test-Path (Join-Path $Root '.git')) -and (Get-Command git -ErrorAction SilentlyContinue)) {
    $un = @(& git --no-optional-locks -C $Root status --porcelain --untracked-files=all -- src frontend/src 2>$null | Where-Object { $_ -match '^\?\? ' } | ForEach-Object { $_.Substring(3) })
    if ($un.Count) { Warn '未追蹤的原始碼檔。完成回報要列出，提交時一併加入' $un } else { Pass '沒有未追蹤的原始碼檔' }
}

Write-Host ''
if ($script:fail -gt 0) { Write-Host "共 $($script:fail) 項未通過" -ForegroundColor Red; exit 1 }
Write-Host '自動檢查全部通過；checklist 的人工項目仍需逐項確認' -ForegroundColor Green
exit 0
