<#
.SYNOPSIS
  檢查 docs/modernization 的完整性與交叉對照。文件階段完成回報前執行。
.EXAMPLE
  pwsh -File verify-docs.ps1 -Root C:\github\newProject
#>
param(
    [Parameter(Mandatory = $true)][string]$Root
)

$doc = Join-Path $Root 'docs\modernization'
$script:fail = 0
function Pass([string]$m) { Write-Host "PASS  $m" -ForegroundColor Green }
function Fail([string]$m) { Write-Host "FAIL  $m" -ForegroundColor Red; $script:fail++ }
function Ids([string]$t, [string]$prefix) {
    @([regex]::Matches($t, "\b$prefix\d{2,}\b") | ForEach-Object { $_.Value } | Sort-Object -Unique)
}
function Has([string]$t, [string]$id) { $t -match "\b$([regex]::Escape($id))\b" }

$names = @(
    'README.md', '00-project-parameters.md', '01-legacy-architecture.md',
    '02-legacy-function-inventory.md', '03-legacy-api-inventory.md',
    '04-target-architecture.md', '05-rest-api-specification.md',
    '06-api-migration-mapping.md', '07-migration-roadmap.md', '08-backend-assumptions.md'
)
$text = @{}
foreach ($n in $names) {
    $p = Join-Path $doc $n
    if (Test-Path $p) { $text[$n] = Get-Content $p -Raw -Encoding UTF8 } else { Fail "缺少 $n" }
}
if ($script:fail -gt 0) { exit 1 }
Pass '10 份文件都存在'

$t03 = $text['03-legacy-api-inventory.md']
$t05 = $text['05-rest-api-specification.md']
$t06 = $text['06-api-migration-mapping.md']
$t07 = $text['07-migration-roadmap.md']

# 03 的每個舊入口都要在 06 出現，且在 03 有自己的一節
$legacy = @(Ids $t03 'L') + @(Ids $t03 'P')
if ($legacy.Count -eq 0) { Fail '03 找不到 L 或 P 編號' }
else {
    $miss = @($legacy | Where-Object { -not (Has $t06 $_) })
    if ($miss.Count) { Fail "03 的入口未出現在 06：$($miss -join ', ')" } else { Pass "03 的 $($legacy.Count) 個入口都出現在 06" }

    $headings = @([regex]::Matches($t03, '(?m)^#{2,6} .*$') | ForEach-Object { $_.Value })
    $noSec = @($legacy | Where-Object { $id = $_; -not ($headings | Where-Object { $_ -match "\b$id\b" }) })
    if ($noSec.Count) { Fail "03 沒有逐一詳細分析小節：$($noSec -join ', ')" } else { Pass '03 每個入口都有自己的小節' }
}

# 05 的每支新 API 都要在 06 反向對照、07 任務、05 自己的小節出現
$apis = @(Ids $t05 'N')
if ($apis.Count -eq 0) { Fail '05 找不到 N 編號' }
else {
    $m6 = @($apis | Where-Object { -not (Has $t06 $_) })
    $m7 = @($apis | Where-Object { -not (Has $t07 $_) })
    $h5 = @([regex]::Matches($t05, '(?m)^#{2,6} .*$') | ForEach-Object { $_.Value })
    $mh = @($apis | Where-Object { $id = $_; -not ($h5 | Where-Object { $_ -match "\b$id\b" }) })
    if ($m6.Count) { Fail "05 的 API 未出現在 06：$($m6 -join ', ')" } else { Pass "05 的 $($apis.Count) 支 API 都出現在 06" }
    if ($m7.Count) { Fail "05 的 API 未出現在 07 任務：$($m7 -join ', ')" } else { Pass '05 的 API 都出現在 07' }
    if ($mh.Count) { Fail "05 沒有逐一規格小節：$($mh -join ', ')" } else { Pass '05 每支 API 都有自己的小節' }
}

# 其他文件引用的 Q、D、S 都要在 06 定義
$defined = @([regex]::Matches($t06, '(?m)^\|\s*([QDS]\d{2,})\b') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$used = @()
foreach ($n in $names) { if ($n -ne '06-api-migration-mapping.md') { $used += Ids $text[$n] '[QDS]' } }
$undef = @($used | Sort-Object -Unique | Where-Object { $defined -notcontains $_ })
if ($undef.Count) { Fail "引用了 06 沒有定義的編號：$($undef -join ', ')" } else { Pass "Q、D、S 編號都在 06 定義（共 $($defined.Count) 個）" }

# 00 至 08：每個 ## 節都要有表、清單、程式碼區塊，或寫「無」
$thin = @()
foreach ($n in $names | Where-Object { $_ -ne 'README.md' }) {
    $parts = [regex]::Split($text[$n], '(?m)^(?=## )')
    foreach ($s in $parts) {
        if ($s -notmatch '^## ') { continue }
        $head = ($s -split "`n")[0].Trim()
        $body = $s.Substring($head.Length)
        if ($body -match '(?m)^\s*(\||[-*] |\d+\. |```)' -or $body -match '無') { continue }
        $thin += "$n > $head"
    }
}
if ($thin.Count) { Fail "只有摘要、沒有表或逐項列舉的節：`n      $($thin -join "`n      ")" } else { Pass '每一節都有表或逐項列舉' }

# 機敏資訊
$leak = @()
foreach ($n in $names) {
    $lines = $text[$n] -split "`n"
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $l = $lines[$i]
        if ($l -match '(?i)(password|passwd|pwd)\s*[:=]\s*[^\s|`$\{<*]' -or $l -match 'jdbc:[a-z]+:[^\s|`]*@[\w.-]+[:/]') {
            $leak += "${n}:$($i + 1)"
        }
    }
}
if ($leak.Count) { Fail "疑似帳密或連線字串：$($leak -join ', ')" } else { Pass '沒有疑似帳密或連線字串' }

Write-Host ''
if ($script:fail -gt 0) { Write-Host "共 $($script:fail) 項未通過" -ForegroundColor Red; exit 1 }
Write-Host '全部通過' -ForegroundColor Green
exit 0
