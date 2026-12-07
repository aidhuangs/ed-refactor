<#
.SYNOPSIS
  檢查 docs/modernization 的完整性與交叉對照。文件階段完成回報前執行。只讀，不修改任何檔案。
.PARAMETER Root
  新程式目錄。
.PARAMETER Legacy
  舊系統目錄。提供時會重新掃描舊系統，確認設定檔宣告的每個入口都寫進 03。
.EXAMPLE
  pwsh -File verify-docs.ps1 -Root C:\github\newProject -Legacy C:\github\oldProject
#>
param(
    [Parameter(Mandatory = $true)][string]$Root,
    [string]$Legacy
)

$doc = Join-Path $Root 'docs\modernization'
$script:fail = 0
function Pass([string]$m) { Write-Host "PASS  $m" -ForegroundColor Green }
function Fail([string]$m) { Write-Host "FAIL  $m" -ForegroundColor Red; $script:fail++ }
function Warn([string]$m) { Write-Host "WARN  $m" -ForegroundColor Yellow }
function Ids([string]$t, [string]$prefix) {
    @([regex]::Matches($t, "\b$prefix\d{2,}\b") | ForEach-Object { $_.Value } | Sort-Object -Unique)
}
function Has([string]$t, [string]$id) { $t -match "\b$([regex]::Escape($id))\b" }
function Expand-Fids([string]$t) {
    $set = New-Object 'System.Collections.Generic.HashSet[string]'
    if (-not $t) { return $set }
    foreach ($m in [regex]::Matches($t, '\bF(\d+)[ \t]*[至到~\-–—]+[ \t]*F(\d+)\b')) {
        $wa = $m.Groups[1].Value
        $wb = $m.Groups[2].Value
        $w = [Math]::Max($wa.Length, $wb.Length)
        $a = [int]$wa
        $b = [int]$wb
        if ($a -gt $b) { $tmp = $a; $a = $b; $b = $tmp }
        for ($i = $a; $i -le $b; $i++) { [void]$set.Add('F' + $i.ToString().PadLeft($w, '0')) }
    }
    foreach ($m in [regex]::Matches($t, '\bF\d+\b')) { [void]$set.Add($m.Value) }
    return $set
}
function SectionBody([string]$t, [string]$titlePattern) {
    $m = [regex]::Match($t, "(?ms)^#{2,6} [^\r\n]*$titlePattern[^\r\n]*\r?\n(.*?)(?=^#{2,6} |\z)")
    if (-not $m.Success) { return $null }
    return $m.Groups[1].Value
}
function Split-MdRow([string]$line) {
    $line = $line.Trim()
    if ($line.StartsWith('|')) { $line = $line.Substring(1) }
    if ($line.EndsWith('|')) { $line = $line.Substring(0, $line.Length - 1) }
    $cells = New-Object System.Collections.Generic.List[string]
    $buf = New-Object System.Text.StringBuilder
    $inCode = $false
    foreach ($ch in $line.ToCharArray()) {
        if ($ch -eq '`') { $inCode = -not $inCode; [void]$buf.Append($ch); continue }
        if ($ch -eq '|' -and -not $inCode) {
            $cells.Add($buf.ToString().Trim())
            $buf = New-Object System.Text.StringBuilder
            continue
        }
        [void]$buf.Append($ch)
    }
    $cells.Add($buf.ToString().Trim())
    # 以單一陣列送出。呼叫端不要再加 @()：那會多包一層，第 0 格變成整列。
    Write-Output -NoEnumerate -InputObject $cells.ToArray()
}
function Count-CodeSpans([string]$cell) {
    return @([regex]::Matches($cell, '`[^`]*`')).Count
}
function Test-SepRow($cells) {
    if ($cells.Count -eq 0) { return $true }
    foreach ($c in $cells) {
        if ($c -notmatch '^:?-+:?$') { return $false }
    }
    return $true
}

$names = @(
    'README.md', '00-project-parameters.md', '01-legacy-architecture.md',
    '02-legacy-function-inventory.md', '03-legacy-api-inventory.md',
    '04-target-architecture.md', '05-rest-api-specification.md',
    '06-api-migration-mapping.md', '07-migration-roadmap.md', '08-backend-assumptions.md',
    '09-decisions-and-open-items.md'
)
$core = '03-legacy-api-inventory.md', '05-rest-api-specification.md', '06-api-migration-mapping.md', '07-migration-roadmap.md'
$text = @{}
$missing = @()
foreach ($n in $names) {
    $p = Join-Path $doc $n
    if (Test-Path $p) { $text[$n] = Get-Content $p -Raw -Encoding UTF8 } else { $missing += $n; $text[$n] = '' }
}
if ($missing.Count) { Fail "缺少 $($missing -join '、')" } else { Pass '11 份文件都存在' }
# 03、05、06、07 缺任何一份就無法交叉對照；其他文件缺少時繼續檢查，一次列出所有問題
if (@($missing | Where-Object { $core -contains $_ }).Count) { exit 1 }

$t00 = $text['00-project-parameters.md']
$t03 = $text['03-legacy-api-inventory.md']
$t05 = $text['05-rest-api-specification.md']
$t06 = $text['06-api-migration-mapping.md']
$t07 = $text['07-migration-roadmap.md']

# 03 的每個舊入口都要在 06 出現，且在 03 有自己的一節
$legacyIds = @(Ids $t03 'L') + @(Ids $t03 'P')
if ($legacyIds.Count -eq 0) { Fail '03 找不到 L 或 P 編號' }
else {
    $miss = @($legacyIds | Where-Object { -not (Has $t06 $_) })
    if ($miss.Count) { Fail "03 的入口未出現在 06：$($miss -join ', ')" } else { Pass "03 的 $($legacyIds.Count) 個入口都出現在 06" }

    $headings = @([regex]::Matches($t03, '(?m)^#{2,6} .*$') | ForEach-Object { $_.Value })
    $noSec = @($legacyIds | Where-Object { $id = $_; -not ($headings | Where-Object { $_ -match "\b$id\b" }) })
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

# 05 每支 API 的行為案例：T 編號不重複；至少一個正常與一個錯誤；寫入 API 另有副作用
$sec = @{}
$cur = $null
foreach ($line in ($t05 -split "`n")) {
    if ($line -match '^#{2,6} ') {
        $m = [regex]::Match($line, '\bN\d{2,}\b')
        if ($m.Success) { $cur = $m.Value; if (-not $sec.ContainsKey($cur)) { $sec[$cur] = @{ Head = $line; Rows = @() } } }
        elseif ($line -match '^## ') { $cur = $null }
        continue
    }
    if ($cur -and $line -match '^\s*\|' -and $line -match '\bT\d{2,}\b') { $sec[$cur].Rows += $line }
}
$allRows = @($sec.Values | ForEach-Object { $_.Rows })
if ($apis.Count -and $allRows.Count -eq 0) { Fail '05 沒有行為案例。每支 API 的小節要有 T 編號的案例表（見 docs-spec 的 05）' }
elseif ($apis.Count) {
    $ids = @($allRows | ForEach-Object { [regex]::Match($_, '\bT\d{2,}\b').Value })
    $dup = @($ids | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
    if ($dup.Count) { Fail "行為案例編號重複：$($dup -join ', ')" }
    $lack = @()
    foreach ($id in $apis) {
        if (-not $sec.ContainsKey($id)) { continue }
        $rows = $sec[$id].Rows
        $need = @('正常', '錯誤')
        if ($sec[$id].Head -match '\b(POST|PUT|PATCH|DELETE)\b') { $need += '副作用' }
        $no = @($need | Where-Object { $c = $_; -not ($rows | Where-Object { $_ -match $c }) })
        if ($no.Count) { $lack += "$id 缺 $($no -join '、')" }
    }
    if ($lack.Count) { Fail "行為案例不足：$($lack -join '；')" } else { Pass "每支 API 都有行為案例（共 $($ids.Count) 個）" }
}

# 其他文件引用的 Q、D、S 都要在 06 定義。{{D10}} 與 00 的參數編號不算決策
$defined = @([regex]::Matches($t06, '(?m)^\|\s*([QDS]\d{2,})\b') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$params = @([regex]::Matches($t00, '(?m)^\|\s*([A-F]\d{1,2})\s*\|') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$used = @()
foreach ($n in $names) {
    if ($n -in '06-api-migration-mapping.md', '00-project-parameters.md') { continue }
    $used += Ids ([regex]::Replace($text[$n], '\{\{[A-F]\d+\}\}', '')) '[QDS]'
}
$undef = @($used | Sort-Object -Unique | Where-Object { $defined -notcontains $_ -and $params -notcontains $_ })
if ($undef.Count) { Fail "引用了 06 沒有定義的編號：$($undef -join ', ')" } else { Pass "Q、D、S 編號都在 06 定義（共 $($defined.Count) 個）" }

# 09：建議與待確認的單一清單。06 的每個 Q、D、00 待確認參數、08 的每個 U 都要出現
$t09 = $text['09-decisions-and-open-items.md']
$t02 = $text['02-legacy-function-inventory.md']
$t01 = $text['01-legacy-architecture.md']
$t04 = $text['04-target-architecture.md']
$t08 = $text['08-backend-assumptions.md']
if ($t09 -notmatch '仍待確認' -or $t09 -notmatch '建議') { Fail '09 沒有「仍待確認」或「建議」' } else { Pass '09 有仍待確認與建議' }
if ($text['README.md'] -notmatch '09-decisions-and-open-items') { Fail 'README 沒有連到 09' } else { Pass 'README 連到 09' }
$dq = @([regex]::Matches($t06, '(?m)^\|\s*([QD]\d{2,})\s*\|') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$miss09 = @($dq | Where-Object { -not (Has $t09 $_) })
if ($miss09.Count) { Fail "09 沒有列出：$($miss09 -join ', ')" } else { Pass "09 列出 06 的 $($dq.Count) 個 Q、D" }
$pending = ''
$pm = [regex]::Match($t00, '(?s)## [^\r\n]*待確認[^\r\n]*\r?\n(.*?)(?=\r?\n## |\z)')
if ($pm.Success) { $pending = $pm.Groups[1].Value }
$pids = @([regex]::Matches($pending, '(?m)^\|\s*([A-F]\d{1,2})\s*\|') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$mp = @($pids | Where-Object { -not (Has $t09 $_) })
if ($mp.Count) { Fail "09 沒有列出待確認參數：$($mp -join ', ')" }
elseif ($pids.Count) { Pass "09 列出 $($pids.Count) 個待確認參數" }
$uids = @(Ids $t08 'U')
$mu = @($uids | Where-Object { -not (Has $t09 $_) })
if ($mu.Count) { Fail "09 沒有列出：$($mu -join ', ')" }
elseif ($uids.Count) { Pass "09 列出 $($uids.Count) 個未驗證項目" }

# 02：每個功能有流程圖標題；程序表列出每個功能並寫回傳
if ($t02 -notmatch '```mermaid' -or $t02 -notmatch '業務') { Fail '02 沒有業務流程圖' } else { Pass '02 有業務流程圖' }
$fids = @([regex]::Matches($t02, '(?m)^\|\s*(F\d+)\s*\|') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$headText = ([regex]::Matches($t02, '(?m)^#{2,6}[^\r\n]*') | ForEach-Object { $_.Value }) -join "`n"
$inHead = Expand-Fids $headText
$missF = @($fids | Where-Object { -not $inHead.Contains($_) })
if ($missF.Count) { Fail "02 的功能沒有流程圖標題：$($missF -join ', ')" }
elseif ($fids.Count) { Pass "02 的 $($fids.Count) 個功能都有流程圖標題" }
$proc = SectionBody $t02 '程序'
if ($null -eq $proc -or $proc -notmatch '回傳') { Fail '02 沒有程序與回傳值' }
else {
    $inProc = Expand-Fids $proc
    $missP = @($fids | Where-Object { -not $inProc.Contains($_) })
    if ($missP.Count) { Fail "02 的程序表沒有這些功能：$($missP -join ', ')" } else { Pass '02 的程序表含回傳值' }
}

# 01：資料庫、各功能的表、表關係
if ($t01 -notmatch '(?m)^#{2,6}[^\r\n]*資料庫') { Fail '01 沒有資料庫清單' } else { Pass '01 有資料庫清單' }
$tableUse = SectionBody $t01 '各功能使用的表'
if ($null -eq $tableUse) { Fail '01 沒有各功能使用的表' }
else {
    $inUse = Expand-Fids $tableUse
    $missT = @($fids | Where-Object { -not $inUse.Contains($_) })
    if ($missT.Count) { Fail "01 的各功能使用的表沒有這些功能：$($missT -join ', ')" } else { Pass '01 有各功能使用的表' }
}
$rel = SectionBody $t01 '關係'
if ($null -eq $rel) { Fail '01 沒有表關係' }
elseif ($rel -notmatch 'erDiagram' -and $rel -notmatch '無') { Fail '01 的表關係沒有 erDiagram，也沒有寫無' }
else { Pass '01 有表關係' }

# 04：整體架構圖
if ($t04 -notmatch '```mermaid' -or $t04 -notmatch 'flowchart') { Fail '04 沒有整體架構圖' } else { Pass '04 有整體架構圖' }

# 流程圖：一行以 Mermaid 保留字開頭再接箭頭會整張圖失敗。call 等字定義成節點也擋下。
$reservedHit = @()
foreach ($n in $names) {
    foreach ($block in [regex]::Matches($text[$n], '(?ms)^```mermaid\r?\n(.*?)```')) {
        $body = $block.Groups[1].Value
        foreach ($hit in [regex]::Matches($body, '(?m)^\s*(call|click|style|classDef|class|linkStyle|end|default)\s+(-->|---|==>|-\.->)')) {
            $reservedHit += "$n $($hit.Groups[1].Value)"
        }
        foreach ($hit in [regex]::Matches($body, '(?m)^\s*(call|style|classDef|class|linkStyle|end|default)\s*\[')) {
            $reservedHit += "$n $($hit.Groups[1].Value)"
        }
    }
}
if ($reservedHit.Count) { Fail "流程圖把 Mermaid 保留字當節點：$($reservedHit -join ', ')" } else { Pass '流程圖沒有把保留字當節點' }

# 01：使用中的表一物一列；各功能的物件欄不塞進整份 FROM
$catalog = SectionBody $t01 '使用中的表'
$packed = $false
if ($catalog) {
    foreach ($line in ($catalog -split '\r?\n')) {
        if ($line -notmatch '^\s*\|') { continue }
        $cells = Split-MdRow $line
        if (Test-SepRow $cells) { continue }
        if ((Count-CodeSpans $cells[0]) -ge 2) { $packed = $true }
    }
}
$tableUseRows = SectionBody $t01 '各功能使用的表'
if ($tableUseRows) {
    foreach ($line in ($tableUseRows -split '\r?\n')) {
        if ($line -notmatch '^\s*\|') { continue }
        $cells = Split-MdRow $line
        if ($cells.Count -lt 3 -or (Test-SepRow $cells)) { continue }
        if ((Count-CodeSpans $cells[2]) -ge 3) { $packed = $true }
    }
}
if ($packed) { Fail '01 把多個物件寫在同一列' } else { Pass '01 的表一物一列' }

# 00 至 09：每個 ## 節都要有表、清單、程式碼區塊，或寫「無」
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

# 續作與切換
if ($text['README.md'] -match '階段狀態') { Pass 'README 有階段狀態表' } else { Fail 'README 沒有「階段狀態」表，下次無法判斷從哪裡續作' }
if ($t07 -match '切換策略') { Pass '07 寫了切換策略' } else { Fail '07 沒有「切換策略」，新舊並行或一次切換與回退方式尚未決定' }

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

# 舊系統設定檔宣告的入口都要寫進 03
if ($Legacy) {
    $scan = Join-Path $PSScriptRoot 'scan-legacy.ps1'
    $rows = @(& $scan -Legacy $Legacy -NamesOnly | Where-Object { $_ -match "^[DR]`t" } | ForEach-Object { , ($_ -split "`t") })
    if ($rows.Count -eq 0) { Warn "scan-legacy.ps1 在 $Legacy 找不到任何入口，略過與舊系統的對照" }
    else {
        $d = @($rows | Where-Object { $_[0] -eq 'D' })
        # 入口名稱可能以非文字字元開頭或結尾（例如 /report/*、*.do），不能用 \b
        function HasName([string]$t, [string]$name) { [regex]::IsMatch($t, '(?<![A-Za-z0-9_])' + [regex]::Escape($name) + '(?![A-Za-z0-9_])') }
        $missD = @($d | Where-Object { -not (HasName $t03 $_[1]) } | ForEach-Object { "$($_[1])（$($_[3])）" })
        if ($missD.Count) { Fail "舊系統宣告的入口沒有寫進 03：`n      $($missD -join "`n      ")" } else { Pass "舊系統宣告的 $($d.Count) 個入口都寫進 03" }
        $missR = @($rows | Where-Object { $_[0] -eq 'R' -and -not (HasName $t03 $_[1]) } | ForEach-Object { "$($_[2])（$($_[3])）" })
        if ($missR.Count) { Warn "頁面引用但設定沒有宣告的 URL，在 03 找不到完整名稱。已用縮寫列出的可略過，其餘補進入口總表或失效 URL：`n      $($missR -join "`n      ")" }
    }
} else { Warn '未提供 -Legacy，略過「舊系統宣告的入口都寫進 03」的對照' }

Write-Host ''
if ($script:fail -gt 0) { Write-Host "共 $($script:fail) 項未通過" -ForegroundColor Red; exit 1 }
Write-Host '全部通過' -ForegroundColor Green
exit 0
