<#
.SYNOPSIS
  唯讀掃描舊系統，列出宣告的 HTTP 入口、頁面引用的 URL、filter 順序、背景工作、共用元件、
  session key、資料庫呼叫點、疑似硬編碼憑證的位置與大檔案。
  文件階段開始時執行，輸出當作 01 至 03 的起點與證據索引；不取代逐一讀原始碼。
.PARAMETER Legacy
  舊系統目錄。只讀，不寫入。
.PARAMETER Out
  輸出 markdown 的檔案路徑。省略時印到畫面。不可位於舊系統目錄內。
.PARAMETER NamesOnly
  只輸出機器可讀的清單（D=宣告、R=頁面引用但未宣告），供 verify-docs.ps1 使用。
.PARAMETER MaxRows
  每張表最多列數。超過時在表後註明省略數量。
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scan-legacy.ps1 -Legacy C:\github\oldProject -Out C:\github\newProject\docs\modernization\legacy-scan.md
#>
param(
    [Parameter(Mandatory = $true)][string]$Legacy,
    [string]$Out,
    [switch]$NamesOnly,
    [int]$MaxRows = 200
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $Legacy -PathType Container)) { Write-Host "FAIL  找不到舊系統目錄：$Legacy" -ForegroundColor Red; exit 1 }
$root = (Resolve-Path $Legacy).Path.TrimEnd('\')
if ($Out) {
    $outFull = [IO.Path]::GetFullPath($Out)
    if ($outFull.StartsWith($root + '\', [StringComparison]::OrdinalIgnoreCase)) {
        Write-Host 'FAIL  -Out 不可位於舊系統目錄內（舊系統只讀）' -ForegroundColor Red; exit 1
    }
}

$skipDir = '\\(\.git|\.idea|\.settings|\.svn|target|build|dist|bin|classes|node_modules)\\'
$all = @(Get-ChildItem -Recurse -File $root -ErrorAction SilentlyContinue | Where-Object { ($_.FullName + '\') -notmatch $skipDir })
function Rel([string]$p) { $p.Substring($root.Length + 1) -replace '\\', '/' }
function ReadText($f) { try { [IO.File]::ReadAllText($f.FullName) } catch { '' } }
function ReadLines($f) { try { @([IO.File]::ReadAllLines($f.FullName)) } catch { @() } }
# 把註解換成等量換行，行號才對得上
function StripXmlComments([string]$t) {
    [regex]::Replace($t, '(?s)<!--.*?-->', { param($m) "`n" * ([regex]::Matches($m.Value, "`n").Count) })
}
function LineOf([string]$t, [int]$index) { ([regex]::Matches($t.Substring(0, $index), "`n").Count) + 1 }
function Attr([string]$tag, [string]$name) {
    $m = [regex]::Match($tag, "\b$name\s*=\s*[""']([^""']*)[""']")
    if ($m.Success) { $m.Groups[1].Value } else { '' }
}
function Cell([string]$s) { if ($null -eq $s) { '' } else { ($s -replace '\|', '\|' -replace '\s+', ' ').Trim() } }
function AddTo($map, [string]$key, [string]$loc) {
    if (-not $map.ContainsKey($key)) { $map[$key] = New-Object System.Collections.ArrayList }
    [void]$map[$key].Add($loc)
}

$declared = New-Object System.Collections.ArrayList   # Kind, Name, Url, Class, Method, Result, Where
$includes = New-Object System.Collections.ArrayList
$filters = New-Object System.Collections.ArrayList
$others = New-Object System.Collections.ArrayList
$configs = New-Object System.Collections.ArrayList
$beans = @{}                                          # Spring bean id -> class
$beanRows = New-Object System.Collections.ArrayList

$java = @($all | Where-Object { $_.Extension -eq '.java' })
$srcClasses = @{}
foreach ($f in $java) { $srcClasses[[IO.Path]::GetFileNameWithoutExtension($f.Name)] = $true }
$xmlFiles = @($all | Where-Object { $_.Extension -eq '.xml' -and $_.Length -lt 3MB })

# ---- Spring bean XML：bean id 對到類別，找出不在原始碼的共用元件 ----
foreach ($f in $xmlFiles) {
    $t = ReadText $f
    if ($t -notmatch '<beans\b') { continue }
    $t = StripXmlComments $t
    [void]$configs.Add([pscustomobject]@{ File = Rel $f.FullName; Kind = 'Spring bean 設定'; Lines = ($t -split "`n").Count })
    foreach ($b in [regex]::Matches($t, '<bean\b[^>]*>')) {
        $cls = Attr $b.Value 'class'
        $id = Attr $b.Value 'id'
        if (-not $id) { $id = Attr $b.Value 'name' }
        if (-not $cls) { continue }
        if ($id) { $beans[$id] = $cls }
        [void]$beanRows.Add([pscustomobject]@{ Id = $id; Class = $cls; Where = "$(Rel $f.FullName):$(LineOf $t $b.Index)" })
    }
}
function ResolveClass([string]$c) { if ($c -and $beans.ContainsKey($c)) { "$c → $($beans[$c])" } else { $c } }
function InSource([string]$c) {
    if ($beans.ContainsKey($c)) { $c = $beans[$c] }
    $srcClasses.ContainsKey(($c -split '\.')[-1])
}

# ---- Struts 2 ----
$ext2 = 'action'
foreach ($f in $all | Where-Object { $_.Name -eq 'struts.properties' }) {
    $m = [regex]::Match((ReadText $f), '(?m)^\s*struts\.action\.extension\s*=\s*(\w+)')
    if ($m.Success) { $ext2 = $m.Groups[1].Value }
}
foreach ($f in $xmlFiles | Where-Object { $_.Name -match '^struts.*\.xml$' -and $_.Name -notmatch '^struts-config' }) {
    $t = StripXmlComments (ReadText $f)
    if ($t -notmatch '<struts\b') { continue }
    [void]$configs.Add([pscustomobject]@{ File = Rel $f.FullName; Kind = 'Struts 2 設定'; Lines = ($t -split "`n").Count })
    $m = [regex]::Match($t, '<constant\b[^>]*name\s*=\s*"struts\.action\.extension"[^>]*>')
    if ($m.Success -and (Attr $m.Value 'value')) { $ext2 = (Attr $m.Value 'value').Split(',')[0] }
    foreach ($i in [regex]::Matches($t, '<include\b[^>]*>')) {
        $file = Attr $i.Value 'file'
        $found = @($all | Where-Object { $_.Name -eq (Split-Path $file -Leaf) }).Count -gt 0
        [void]$includes.Add([pscustomobject]@{ File = $file; InSource = $found; Where = "$(Rel $f.FullName):$(LineOf $t $i.Index)" })
    }
    $pkgs = @([regex]::Matches($t, '<package\b[^>]*>'))
    foreach ($a in [regex]::Matches($t, '(?s)<action(?=[\s/>])([^>]*?)(/>|>(.*?)</action>)')) {
        $tag = $a.Groups[1].Value
        $name = Attr $tag 'name'
        if (-not $name) { continue }
        $ns = ''
        foreach ($p in $pkgs) { if ($p.Index -lt $a.Index) { $ns = Attr $p.Value 'namespace' } }
        $res = @([regex]::Matches($a.Groups[3].Value, '(?s)<result\b([^>]*)>(.*?)</result>') | ForEach-Object {
                $ty = Attr $_.Groups[1].Value 'type'
                $v = ([regex]::Replace($_.Groups[2].Value, '<[^>]+>', ' ')).Trim()
                if ($ty) { "[$ty] $v" } else { $v }
            } | Where-Object { $_ } | Sort-Object -Unique)
        [void]$declared.Add([pscustomobject]@{
                Kind = 'Struts2'; Name = $name; Url = ("$ns/$name.$ext2" -replace '//+', '/'); Class = Attr $tag 'class'
                Method = Attr $tag 'method'; Result = ($res -join '、'); Where = "$(Rel $f.FullName):$(LineOf $t $a.Index)"
            })
    }
}

# ---- web.xml ----
$ext1 = 'do'
foreach ($f in $xmlFiles | Where-Object { $_.Name -eq 'web.xml' }) {
    $t = StripXmlComments (ReadText $f)
    [void]$configs.Add([pscustomobject]@{ File = Rel $f.FullName; Kind = 'web.xml'; Lines = ($t -split "`n").Count })
    $cls = @{}
    foreach ($s in [regex]::Matches($t, '(?s)<(servlet|filter)>(.*?)</\1>')) {
        $sn = [regex]::Match($s.Groups[2].Value, '<(?:servlet|filter)-name>\s*([^<]+?)\s*<').Groups[1].Value
        $sc = [regex]::Match($s.Groups[2].Value, '<(?:servlet-class|filter-class|jsp-file)>\s*([^<]+?)\s*<').Groups[1].Value
        $cls["$($s.Groups[1].Value):$sn"] = $sc
    }
    $order = 0
    foreach ($s in [regex]::Matches($t, '(?s)<filter-mapping>(.*?)</filter-mapping>')) {
        $order++
        $fn = [regex]::Match($s.Groups[1].Value, '<filter-name>\s*([^<]+?)\s*<').Groups[1].Value
        $target = @([regex]::Matches($s.Groups[1].Value, '<(?:url-pattern|servlet-name)>\s*([^<]+?)\s*<') | ForEach-Object { $_.Groups[1].Value }) -join '、'
        [void]$filters.Add([pscustomobject]@{ Order = $order; Name = $fn; Class = $cls["filter:$fn"]; Target = $target; Where = "$(Rel $f.FullName):$(LineOf $t $s.Index)" })
    }
    foreach ($s in [regex]::Matches($t, '(?s)<servlet-mapping>(.*?)</servlet-mapping>')) {
        $sn = [regex]::Match($s.Groups[1].Value, '<servlet-name>\s*([^<]+?)\s*<').Groups[1].Value
        $sc = $cls["servlet:$sn"]
        foreach ($u in [regex]::Matches($s.Groups[1].Value, '<url-pattern>\s*([^<]+?)\s*<')) {
            $pat = $u.Groups[1].Value
            if ($sc -match 'ActionServlet' -and $pat -match '^\*\.(\w+)$') { $ext1 = $Matches[1] }
            [void]$declared.Add([pscustomobject]@{ Kind = 'Servlet'; Name = $pat; Url = $pat; Class = $sc; Method = ''; Result = ''; Where = "$(Rel $f.FullName):$(LineOf $t $s.Index)" })
        }
    }
    foreach ($s in [regex]::Matches($t, '<listener-class>\s*([^<]+?)\s*<')) {
        [void]$others.Add([pscustomobject]@{ Kind = 'Listener'; Value = $s.Groups[1].Value; Where = "$(Rel $f.FullName):$(LineOf $t $s.Index)" })
    }
    foreach ($s in [regex]::Matches($t, '<welcome-file>\s*([^<]+?)\s*<')) {
        [void]$others.Add([pscustomobject]@{ Kind = 'Welcome file'; Value = $s.Groups[1].Value; Where = "$(Rel $f.FullName):$(LineOf $t $s.Index)" })
    }
}

# ---- Struts 1 ----
foreach ($f in $xmlFiles | Where-Object { $_.Name -match '^struts-config.*\.xml$' }) {
    $t = StripXmlComments (ReadText $f)
    [void]$configs.Add([pscustomobject]@{ File = Rel $f.FullName; Kind = 'Struts 1 設定'; Lines = ($t -split "`n").Count })
    foreach ($a in [regex]::Matches($t, '(?s)<action(?=[\s/>])([^>]*?)(/>|>(.*?)</action>)')) {
        $tag = $a.Groups[1].Value
        $path = Attr $tag 'path'
        if (-not $path) { continue }
        $fw = @([regex]::Matches($a.Groups[3].Value, '<forward\b[^>]*>') | ForEach-Object { Attr $_.Value 'path' } | Where-Object { $_ } | Sort-Object -Unique)
        if (Attr $tag 'forward') { $fw += Attr $tag 'forward' }
        if (Attr $tag 'input') { $fw += "input:$(Attr $tag 'input')" }
        [void]$declared.Add([pscustomobject]@{
                Kind = 'Struts1'; Name = ($path -split '/')[-1]; Url = "$path.$ext1"; Class = Attr $tag 'type'
                Method = Attr $tag 'parameter'; Result = ($fw -join '、'); Where = "$(Rel $f.FullName):$(LineOf $t $a.Index)"
            })
    }
}

# ---- Java 原始碼：annotation 入口、背景工作、session key、資料庫呼叫、憑證位置 ----
$sessionKeys = @{}
$dbFiles = New-Object System.Collections.ArrayList
$procs = @{}
$seqs = @{}
$bg = New-Object System.Collections.ArrayList
$cred = New-Object System.Collections.ArrayList
$big = New-Object System.Collections.ArrayList
$rxMap = [regex]'@(WebServlet|RequestMapping|GetMapping|PostMapping|PutMapping|DeleteMapping|PatchMapping|Path|WebService)\s*\(([^)]*)\)'
$rxSess = [regex]'(?i)(?:get|set|remove)(?:Session)?Attribute\(\s*(?:[\w\.\(\)]+\s*,\s*)?"([^"]+)"|\bsession\w*\.(?:get|put|remove)\(\s*"([^"]+)"'
$rxDb = [regex]'(?i)\b(prepareStatement|prepareCall|createStatement|executeQuery|executeUpdate|executeBatch|queryForList|queryForObject|queryForMap|queryForInt|createSQLQuery|createNativeQuery)\b'
$rxSql = [regex]'(?i)"\s*(select\s|insert\s+into\s|update\s+[\w\.]+\s+set\b|delete\s+from\s|merge\s+into\s|begin\b|declare\b|\{\s*(\?\s*=\s*)?call\s)'
$rxProc = [regex]'(?i)\{\s*(?:\?\s*=\s*)?call\s+([\w\.\$]+)|\bbegin\s+([\w\.\$]+)\s*\(|"\s*([a-z_][\w\$]*(?:\.[a-z_][\w\$]*){1,2})\s*\(\s*(?:[''"?:]|$)'
$rxSeq = [regex]'(?i)\b([\w\.\$]+)\.nextval\b'
$rxBg = [regex]'@Scheduled\b|\bimplements\s+[\w\s,]*\b(Job|Runnable|MessageListener|ServletContextListener|InitializingBean)\b|\bextends\s+(TimerTask|QuartzJobBean|Thread)\b|\bpublic\s+static\s+void\s+main\s*\('
$rxMethod = [regex]'^\s*(?:public|protected|private)\s+(?:static\s+|final\s+|synchronized\s+|abstract\s+)*[\w<>\[\],\.\s\?]+?\s+(\w+)\s*\([^;]*$'
$rxFunc = [regex]'^\s*function\s+(\w+)\s*\(|^\s*(?:var\s+)?([\w\.]+)\s*[:=]\s*function\s*\('
$index = @{}
$rxCredJava = [regex]'(?i)\b\w*(password|passwd|pwd|secret|apikey|api_key)\w*\s*=\s*"[^"]{3,}"|getConnection\(\s*"[^"]*"\s*,\s*"[^"]+"\s*,\s*"[^"]+"|jdbc:[a-z0-9:]+[^"\s]*@'
foreach ($f in $java) {
    $lines = @(ReadLines $f)
    $rel = Rel $f.FullName
    $isBig = $lines.Count -gt 800
    if ($isBig) { [void]$big.Add([pscustomobject]@{ File = $rel; Lines = $lines.Count }); $index[$rel] = New-Object System.Collections.ArrayList }
    $db = 0; $sql = 0
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $l = $lines[$i]
        $loc = "${rel}:$($i + 1)"
        $isComment = $l.TrimStart() -match '^(//|\*|/\*)'
        if ($isBig -and -not $isComment) {
            $mm = $rxMethod.Match($l)
            if ($mm.Success -and $mm.Groups[1].Value -notmatch '^(if|for|while|switch|catch|return|new)$|^(get|set|is)[A-Z]') { [void]$index[$rel].Add("$($mm.Groups[1].Value):$($i + 1)") }
        }
        if ($l.IndexOf('@') -ge 0) {
            foreach ($m in $rxMap.Matches($l)) {
                $val = [regex]::Match($m.Groups[2].Value, '"([^"]+)"').Groups[1].Value
                if (-not $val -or $isComment) { continue }
                [void]$declared.Add([pscustomobject]@{ Kind = "@$($m.Groups[1].Value)"; Name = $val; Url = $val; Class = [IO.Path]::GetFileNameWithoutExtension($f.Name); Method = ''; Result = ''; Where = $loc })
            }
        }
        if (-not $isComment) {
            $m = $rxBg.Match($l)
            if ($m.Success) { [void]$bg.Add([pscustomobject]@{ Kind = (Cell $m.Value); Where = $loc }) }
            foreach ($m in $rxSess.Matches($l)) {
                $k = if ($m.Groups[1].Success) { $m.Groups[1].Value } else { $m.Groups[2].Value }
                AddTo $sessionKeys $k $loc
            }
            foreach ($m in $rxProc.Matches($l)) {
                $k = if ($m.Groups[1].Success) { $m.Groups[1].Value } elseif ($m.Groups[2].Success) { $m.Groups[2].Value } else { $m.Groups[3].Value }
                if ($k -match '^(java|javax|org|com|net|dojo|document|window)\.' ) { continue }
                AddTo $procs $k $loc
            }
            foreach ($m in $rxSeq.Matches($l)) { AddTo $seqs $m.Groups[1].Value $loc }
            $db += $rxDb.Matches($l).Count
            $sql += $rxSql.Matches($l).Count
        }
        # 只記位置與種類，不輸出該行內容，避免把憑證帶進文件或對話
        if ($rxCredJava.IsMatch($l)) { [void]$cred.Add([pscustomobject]@{ Kind = 'Java 字面'; Where = $loc }) }
    }
    if ($db + $sql -gt 0) { [void]$dbFiles.Add([pscustomobject]@{ File = $rel; Lines = $lines.Count; Calls = $db; Sql = $sql }) }
}

# ---- 設定檔裡的憑證位置、SQL 對映檔、排程設定 ----
$rxCredCfg = [regex]'(?i)^\s*[\w\.\-]*(password|passwd|pwd|secret)[\w\.\-]*\s*[=:]\s*(?!\s*$)(?!\$\{)(?!\{\{)\S|<property\b[^>]*name\s*=\s*"[^"]*(password|passwd|pwd)[^"]*"[^>]*value\s*=\s*"(?!\$\{)[^"]+"|jdbc:[a-z0-9:]+[^"\s<]*@'
foreach ($f in $all | Where-Object { $_.Extension -in '.properties', '.xml', '.yml', '.yaml', '.cfg', '.conf' -and $_.Length -lt 3MB }) {
    $lines = @(ReadLines $f)
    $rel = Rel $f.FullName
    $stmts = 0; $isMap = $false
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $l = $lines[$i]
        if ($rxCredCfg.IsMatch($l)) { [void]$cred.Add([pscustomobject]@{ Kind = '設定檔'; Where = "${rel}:$($i + 1)" }) }
        if ($f.Extension -eq '.xml') {
            if ($l -match '<(sqlMap|mapper|hibernate-mapping)\b') { $isMap = $true }
            if ($l -match '<(select|insert|update|delete|procedure|sql-query|statement)\b') { $stmts++ }
            if ($l -match '(?i)quartz|CronTrigger|SchedulerFactoryBean|<task:scheduled|TimerFactoryBean|JmsTemplate|MessageListenerContainer') {
                [void]$bg.Add([pscustomobject]@{ Kind = (Cell ([regex]::Match($l, '(?i)quartz[\w\.]*|CronTrigger\w*|SchedulerFactoryBean|task:scheduled|TimerFactoryBean|JmsTemplate|MessageListenerContainer').Value)); Where = "${rel}:$($i + 1)" })
            }
        }
    }
    if ($isMap -and $stmts -gt 0) { [void]$dbFiles.Add([pscustomobject]@{ File = $rel; Lines = $lines.Count; Calls = 0; Sql = $stmts }) }
}

# ---- 頁面與前端程式：引用的 URL ----
$viewExt = '.jsp', '.jspf', '.tag', '.html', '.htm', '.xhtml', '.ftl', '.vm', '.js'
$views = @($all | Where-Object { $viewExt -contains $_.Extension -and $_.Name -notmatch '\.min\.js$' -and $_.Length -lt 3MB })
$exts = @($ext2, $ext1, 'action', 'do' | Sort-Object -Unique) -join '|'
# 前面必須是引號或斜線，排除 this.action 這類 JavaScript 屬性
$rxRef = [regex]"(?<=[""'/])([A-Za-z_][A-Za-z0-9_\-]*)\.($exts)\b(?=[""'?#\s)&<;]|$)"
$rxTag = [regex]'<(?:s|html):(?:form|url|a|link|action|submit|rewrite)\b[^>]*\baction\s*=\s*"/?([^"?!]+?)(?:\.\w+)?(?:![\w]+)?"'
$refs = @{}        # key -> 全部位置
$liveRefs = @{}    # key -> 非註解位置
$pages = New-Object System.Collections.ArrayList
foreach ($f in $views) {
    $rel = Rel $f.FullName
    $lines = @(ReadLines $f)
    $isJs = $f.Extension -eq '.js'
    if (-not $isJs) {
        $isPage = $f.Extension -in '.jsp', '.jspf', '.xhtml' -or (($lines | Select-Object -First 40) -join ' ') -match '<html\b'
        if ($isPage) { [void]$pages.Add([pscustomobject]@{ File = $rel; Lines = $lines.Count; Direct = ($rel -notmatch '(^|/)WEB-INF/') }) }
        if ($lines.Count -gt 800) { [void]$big.Add([pscustomobject]@{ File = $rel; Lines = $lines.Count }); $index[$rel] = New-Object System.Collections.ArrayList }
    }
    $block = $null
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $l = $lines[$i]
        $commented = $false
        if ($block) {
            $commented = $true
            if ($l.Contains($block)) { $block = $null }
        } else {
            $ts = $l.TrimStart()
            if ($ts.StartsWith('//')) { $commented = $true }
            foreach ($pair in @(@('<%--', '--%>'), @('<!--', '-->'), @('/*', '*/'))) {
                $s = $l.IndexOf($pair[0])
                if ($s -ge 0 -and $l.IndexOf($pair[1], $s + $pair[0].Length) -lt 0) { $block = $pair[1]; if ($ts.StartsWith($pair[0])) { $commented = $true }; break }
                if ($s -ge 0 -and $ts.StartsWith($pair[0])) { $commented = $true }
            }
        }
        if ($index.ContainsKey($rel) -and -not $commented) {
            $mm = $rxFunc.Match($l)
            if ($mm.Success) { [void]$index[$rel].Add("$(if ($mm.Groups[1].Success) { $mm.Groups[1].Value } else { $mm.Groups[2].Value }):$($i + 1)") }
        }
        if ($l.IndexOf('.') -lt 0 -and $l.IndexOf('action') -lt 0) { continue }
        $keys = @()
        foreach ($m in $rxRef.Matches($l)) { $keys += "$($m.Groups[1].Value).$($m.Groups[2].Value)" }
        foreach ($m in $rxTag.Matches($l)) { $keys += "$(($m.Groups[1].Value -split '/')[-1]).$(if ($l -match '<html:') { $ext1 } else { $ext2 })" }
        foreach ($k in $keys) {
            AddTo $refs $k "${rel}:$($i + 1)$(if ($commented) { '（註解）' })"
            if (-not $commented) { AddTo $liveRefs $k "${rel}:$($i + 1)" }
        }
    }
}

# ---- 交叉比對 ----
$declKeys = @{}
foreach ($d in $declared) {
    $k = switch -Regex ($d.Kind) { '^Struts2$' { "$($d.Name).$ext2" } '^Struts1$' { "$($d.Name).$ext1" } default { $null } }
    $d | Add-Member -NotePropertyName RefKey -NotePropertyValue $k
    if ($k) { $declKeys[$k] = $true }
}
$undeclared = @($refs.Keys | Where-Object { -not $declKeys.ContainsKey($_) } | Sort-Object)
$unreferenced = @($declared | Where-Object { $_.RefKey -and -not $liveRefs.ContainsKey($_.RefKey) })
$skipPkg = '^(org\.springframework|org\.apache|org\.hibernate|org\.quartz|java\.|javax\.|jakarta\.|com\.mchange|net\.sf|com\.opensymphony|oracle\.|com\.zaxxer|org\.mybatis|com\.ibatis)'
$external = @($beanRows | Where-Object { $_.Class -notmatch $skipPkg -and -not $srcClasses.ContainsKey(($_.Class -split '\.')[-1]) } | Group-Object Class | ForEach-Object {
        [pscustomobject]@{ Class = $_.Name; Ids = (@($_.Group | ForEach-Object { $_.Id } | Where-Object { $_ } | Sort-Object -Unique) -join '、'); Where = $_.Group[0].Where }
    })

if ($NamesOnly) {
    foreach ($d in $declared) { "D`t$($d.Name)`t$($d.Kind)`t$($d.Where)" }
    foreach ($u in $undeclared | Where-Object { $liveRefs.ContainsKey($_) }) { "R`t$($u -replace '\.\w+$', '')`t$u`t$($liveRefs[$u][0])" }
    exit 0
}

# ---- 輸出 markdown ----
$sb = New-Object System.Text.StringBuilder
function Line([string]$s) { [void]$sb.AppendLine($s) }
function Table([string]$header, $rows, [scriptblock]$fmt) {
    $rows = @($rows)
    if ($rows.Count -eq 0) { Line '無。'; Line ''; return }
    Line $header
    Line ('|' + ((@($header.Trim('|') -split '\|') | ForEach-Object { '---' }) -join '|') + '|')
    $rows | Select-Object -First $MaxRows | ForEach-Object { Line (& $fmt $_) }
    if ($rows.Count -gt $MaxRows) { Line ''; Line "（另有 $($rows.Count - $MaxRows) 列未列出，加大 -MaxRows 重跑）" }
    Line ''
}
function Locs($list, [int]$max) {
    $list = @($list)
    $s = ($list | Select-Object -First $max | ForEach-Object { "``$_``" }) -join '、'
    if ($list.Count -gt $max) { $s += " 等 $($list.Count) 處" }
    $s
}

Line '# 舊系統掃描結果'
Line ''
Line "由 ``scan-legacy.ps1`` 產生，$(Get-Date -Format 'yyyy-MM-dd HH:mm')。來源：``$root``。路徑相對於舊系統目錄。"
Line ''
Line '這份是機械掃描，只認得設定檔與字面。相依 jar 內的入口、動態組出的 URL、框架預設行為都不在內。每一列寫進 01 至 03 之前，都要打開來源行查證。'
Line ''
Line '## 1. 設定檔'
Line ''
Table '| 檔案 | 類型 | 行數 |' $configs { param($r) "| ``$($r.File)`` | $($r.Kind) | $($r.Lines) |" }
Line "Action 副檔名：Struts 2 ``.$ext2``、Struts 1 ``.$ext1``。Java 原始碼 $($java.Count) 個，頁面與前端檔 $($views.Count) 個。"
Line ''
Line "## 2. 宣告的入口（$($declared.Count) 個）"
Line ''
Line '類別欄的 `id → 類別` 表示 Struts 設定寫的是 Spring bean id。「不在原始碼」表示類別在相依 jar。'
Line ''
$script:rowNo = 0
Table '| # | 類型 | URL | 類別 | 方法 | 結果 | 宣告位置 | 頁面引用 |' $declared {
    param($r)
    $script:rowNo++
    $rc = if (-not $r.RefKey) { '未比對' } elseif ($refs.ContainsKey($r.RefKey)) { "$($refs[$r.RefKey].Count) 處，$(Locs $refs[$r.RefKey] 1)" } else { '0' }
    $cls = ResolveClass $r.Class
    if ($r.Class -and $r.Kind -notmatch '^@' -and -not (InSource $r.Class)) { $cls += '（不在原始碼）' }
    "| $script:rowNo | $($r.Kind) | ``$(Cell $r.Url)`` | $(Cell $cls) | $(Cell $r.Method) | $(Cell $r.Result) | ``$($r.Where)`` | $rc |"
}
Line "## 3. 頁面引用但設定中沒有宣告（$($undeclared.Count) 個）"
Line ''
Line '可能宣告在 include 的檔案或相依 jar，也可能是失效 URL。逐一查證後，列入 03 的入口總表或失效 URL 一節。只出現在註解裡的引用不算呼叫。'
Line ''
Table '| URL | 引用數 | 非註解 | 位置 |' $undeclared { param($r) "| ``$r`` | $($refs[$r].Count) | $(if ($liveRefs.ContainsKey($r)) { $liveRefs[$r].Count } else { 0 }) | $(Locs $refs[$r] 3) |" }
Line "## 4. 已宣告但沒有頁面引用（$($unreferenced.Count) 個）"
Line ''
Line '可能由外部系統、書籤、信件連結、排程或其他入口的 redirect 呼叫。不可直接當成未使用。'
Line ''
Table '| URL | 宣告位置 |' $unreferenced { param($r) "| ``$(Cell $r.Url)`` | ``$($r.Where)`` |" }
Line '## 5. include 的設定檔'
Line ''
Table '| 檔案 | 在原始碼中 | 引用位置 |' $includes { param($r) "| ``$($r.File)`` | $(if ($r.InSource) { '是' } else { '否，查相依 jar' }) | ``$($r.Where)`` |" }
Line '## 6. Filter 順序'
Line ''
Table '| 順序 | 名稱 | 類別 | 對象 | 位置 |' $filters { param($r) "| $($r.Order) | $(Cell $r.Name) | $(Cell $r.Class) | ``$(Cell $r.Target)`` | ``$($r.Where)`` |" }
Line '## 7. Listener 與 welcome file'
Line ''
Table '| 類型 | 值 | 位置 |' $others { param($r) "| $($r.Kind) | $(Cell $r.Value) | ``$($r.Where)`` |" }
Line "## 8. 排程、背景工作與非 HTTP 入口（$($bg.Count) 處）"
Line ''
Line '由外部觸發、不經過頁面的程式。每一項都要在 01 記錄，並在 00 的 E7 填「有」。'
Line ''
Table '| 線索 | 位置 |' $bg { param($r) "| $($r.Kind) | ``$($r.Where)`` |" }
Line "## 9. 類別不在原始碼的 Spring bean（$($external.Count) 個）"
Line ''
Line '共用 jar 提供的元件。01 第 6 節逐一列出，並寫本系統的呼叫點。'
Line ''
Table '| 類別 | bean id | 第一個位置 |' $external { param($r) "| $(Cell $r.Class) | $(Cell $r.Ids) | ``$($r.Where)`` |" }
Line "## 10. 頁面檔（$($pages.Count) 個）"
Line ''
Table '| 檔案 | 行數 | 可直接以 URL 存取 |' ($pages | Sort-Object File) { param($r) "| ``$($r.File)`` | $($r.Lines) | $(if ($r.Direct) { '是' } else { '否（WEB-INF）' }) |" }
Line "## 11. Session 與 request 屬性 key（$($sessionKeys.Count) 個）"
Line ''
Line '只掃 Java 原始碼的字面 key。Filter 或相依 jar 寫入的 key 不在內，要讀該 Filter 或 jar 確認。'
Line ''
Table '| Key | 次數 | 位置 |' ($sessionKeys.Keys | Sort-Object) { param($r) "| ``$r`` | $($sessionKeys[$r].Count) | $(Locs $sessionKeys[$r] 2) |" }
Line '## 12. 資料庫呼叫點'
Line ''
Table '| 檔案 | 行數 | JDBC 呼叫數 | SQL 字面或對映語句數 |' ($dbFiles | Sort-Object { $_.Calls + $_.Sql } -Descending) { param($r) "| ``$($r.File)`` | $($r.Lines) | $($r.Calls) | $($r.Sql) |" }
Line "程序與函式呼叫（字面推測，$($procs.Count) 個）："
Line ''
Table '| 名稱 | 次數 | 位置 |' ($procs.Keys | Sort-Object) { param($r) "| ``$r`` | $($procs[$r].Count) | $(Locs $procs[$r] 2) |" }
Line "Sequence（$($seqs.Count) 個）："
Line ''
Table '| 名稱 | 次數 | 位置 |' ($seqs.Keys | Sort-Object) { param($r) "| ``$r`` | $($seqs[$r].Count) | $(Locs $seqs[$r] 2) |" }
Line "## 13. 疑似硬編碼憑證或連線字串的位置（$($cred.Count) 處）"
Line ''
Line '只列位置，不列內容。文件只寫「檔案:行號有硬編碼憑證」，不要把該行的值複製到文件、程式或回覆。'
Line ''
Table '| 種類 | 位置 |' $cred { param($r) "| $($r.Kind) | ``$($r.Where)`` |" }
Line "## 14. 超過 800 行的檔案（$($big.Count) 個）"
Line ''
Line '不要整檔讀。先用上面各表的行號或搜尋定位，再讀該方法或該段。'
Line ''
Table '| 檔案 | 行數 |' ($big | Sort-Object Lines -Descending) { param($r) "| ``$($r.File)`` | $($r.Lines) |" }
Line '方法與函式索引（名稱:行號，不含 getter 與 setter）。要讀某個方法時，從它的行號讀到下一個行號之前。'
Line ''
foreach ($r in $big | Sort-Object Lines -Descending) {
    if ($index.ContainsKey($r.File) -and $index[$r.File].Count) { Line "- ``$($r.File)``：$($index[$r.File] -join '、')"; Line '' }
}

$text = $sb.ToString()
if ($Out) {
    $dir = Split-Path $outFull -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
    [IO.File]::WriteAllText($outFull, $text, (New-Object Text.UTF8Encoding($false)))
    Write-Host "已寫入 $outFull" -ForegroundColor Green
    Write-Host "宣告入口 $($declared.Count)，未宣告引用 $($undeclared.Count)，無引用宣告 $($unreferenced.Count)，背景工作線索 $($bg.Count)，jar 元件 $($external.Count)，程序 $($procs.Count)，憑證位置 $($cred.Count)，大檔案 $($big.Count)"
} else { $text }
exit 0
