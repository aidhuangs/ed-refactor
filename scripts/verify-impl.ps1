<#
.SYNOPSIS
  檢查實作是否符合 ed-refactor 的硬規則。實作完成回報前執行。
.PARAMETER Root
  新程式目錄。
.PARAMETER ReferenceName
  參考專案的專屬名稱（專案名、namespace、Vault 路徑、domain 等），新程式不應再出現。
.PARAMETER ApiOnly
  純 API 專案，略過前端檢查。
.EXAMPLE
  pwsh -File verify-impl.ps1 -Root C:\github\newProject -ReferenceName gerberbomWeb,gerberbomweb
#>
param(
    [Parameter(Mandatory = $true)][string]$Root,
    [string[]]$ReferenceName = @(),
    [switch]$ApiOnly
)

$script:fail = 0
function Pass([string]$m) { Write-Host "PASS  $m" -ForegroundColor Green }
function Fail([string]$m, [string[]]$items) {
    Write-Host "FAIL  $m" -ForegroundColor Red
    $items | Select-Object -First 30 | ForEach-Object { Write-Host "      $_" }
    $script:fail++
}
function Warn([string]$m, [string[]]$items) {
    Write-Host "WARN  $m" -ForegroundColor Yellow
    $items | Select-Object -First 30 | ForEach-Object { Write-Host "      $_" }
}
function Files([string]$sub, [string[]]$include) {
    $p = Join-Path $Root $sub
    if (-not (Test-Path $p)) { return @() }
    @(Get-ChildItem -Recurse -File $p -Include $include |
        Where-Object { $_.FullName -notmatch '\\(node_modules|target|dist|build|\.git)\\' })
}
function Rel([string]$p) { $p.Substring($Root.TrimEnd('\').Length + 1) }
function Hits($files, [string]$pattern) {
    @($files | Select-String -Pattern $pattern | ForEach-Object { "$(Rel $_.Path):$($_.LineNumber): $($_.Line.Trim())" })
}

$java = Files 'src\main\java' '*.java'
$res = Files 'src\main\resources' '*'
if ($java.Count -eq 0) { Fail '找不到 src\main\java，Root 是否正確？' @(); exit 1 }
$controllers = @($java | Where-Object { (Get-Content $_.FullName -Raw -Encoding UTF8) -match '@RestController\b' })
$advice = @($java | Where-Object { (Get-Content $_.FullName -Raw -Encoding UTF8) -match '@(RestControllerAdvice|ControllerAdvice)\b' })

# 1. 每個 mapping method 都有 @ServicesAuditLog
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

# 2. 不用 field @Autowired
$h = @(Hits $java '@Autowired')
if ($h.Count) { Fail '使用 @Autowired，改用 @RequiredArgsConstructor + private final' $h } else { Pass '沒有 @Autowired' }

# 3. Controller 不直接使用 mapper
$h = @(Hits $controllers '\b\w+Mapper\b\s+\w+\s*[;=]')
if ($h.Count) { Fail 'Controller 直接持有 Mapper' $h } else { Pass 'Controller 沒有直接使用 Mapper' }

# 4. Mapper XML 不用 ${}；程式內常數須在上一行註解寫「常數」或 constant
$xml = @($res | Where-Object { $_.Extension -eq '.xml' })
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
if ($bad.Count) { Fail 'Mapper XML 使用 ${}（字串拼接）' $bad } else { Pass 'Mapper XML 沒有未說明的 ${}' }

# 5. 回應不帶例外原文
$h = @(Hits ($controllers + $advice) '(getMessage\(\)|getLocalizedMessage\(\)|printStackTrace)' | Where-Object { $_ -notmatch '\blog\.(error|warn|info|debug)\(' })
if ($h.Count) { Fail 'Controller 或錯誤處理把例外原文帶出（只能寫在 log）' $h } else { Pass '錯誤回應沒有例外原文' }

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

# 8. 沒有寫死的帳密或連線字串
$all = Files 'src' '*'
$h = @(Hits $all '(?i)\b(password|passwd|pwd|secret|token)\b\s*[:=]\s*[^\s$\{<"''#]')
$h += @(Hits $all 'jdbc:[a-z]+:[^\s"''$]*@[\w.-]+[:/]')
if ($h.Count) { Fail '疑似寫死帳密或連線字串' $h } else { Pass '沒有寫死的帳密或連線字串' }

# 9. 不沿用參考專案的專屬名稱
if ($ReferenceName.Count) {
    $cfg = @(Get-ChildItem -Recurse -File $Root | Where-Object {
        $_.FullName -notmatch '\\(node_modules|target|dist|build|\.git|docs)\\' -and $_.Extension -notin '.png', '.jpg', '.ico', '.gif', '.jar', '.class' })
    $h = @()
    foreach ($n in $ReferenceName) { $h += @(Hits $cfg ([regex]::Escape($n))) }
    if ($h.Count) { Fail "仍出現參考專案名稱（$($ReferenceName -join ', ')）" $h } else { Pass '沒有參考專案的專屬名稱' }
} else { Warn '未提供 -ReferenceName，略過參考專案名稱檢查' @() }

# 10. 剩下的參數佔位符（要列在完成回報）
$deploy = @(Get-ChildItem -Recurse -File $Root -Include *.yaml, *.yml, *.properties, Jenkinsfile, Dockerfile, *.env |
    Where-Object { $_.FullName -notmatch '\\(node_modules|target|dist|\.git)\\' })
$h = @(Hits $deploy '\{\{[A-F]\d+\}\}')
if ($h.Count) { Warn '尚未填入的參數佔位符，需列在完成回報的未實作' $h } else { Pass '沒有剩下的參數佔位符' }

# 11. 前端
if (-not $ApiOnly) {
    $fe = Files 'frontend\src' @('*.ts', '*.tsx')
    if ($fe.Count -eq 0) { Fail '找不到 frontend\src；純 API 專案請加 -ApiOnly' @() }
    else {
        $h = @(Hits ($fe | Where-Object { $_.FullName -notmatch '\\services\\' }) "from\s+['""]axios['""]")
        if ($h.Count) { Fail 'services 以外直接使用 axios' $h } else { Pass '只有 services 使用 axios' }
        $h = @(Hits $fe "from\s+['""][^'""]*(mock|fake|dummy)[^'""]*['""]" | Where-Object { $_ -notmatch '\.(test|spec)\.tsx?:' })
        if ($h.Count) { Fail '仍引用假資料檔' $h } else { Pass '頁面沒有引用假資料檔' }
    }
}

Write-Host ''
if ($script:fail -gt 0) { Write-Host "共 $($script:fail) 項未通過" -ForegroundColor Red; exit 1 }
Write-Host '自動檢查全部通過；checklist 的人工項目仍需逐項確認' -ForegroundColor Green
exit 0
