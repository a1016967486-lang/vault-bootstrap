# ===== Vault Bootstrap v1.2.0 · 一键搭建 =====
# 只读扫描磁盘，只在你指定的新目录里新建文件，不触碰任何已有文件。
# 安全承诺：本脚本不含任何删改、挪动已有文件或联网操作，可放心全文搜索检查。

param(
    [string]$Vault = '',
    [string]$Drives = '',
    [string]$Owner = '',
    [string]$Role = '',
    [string]$AITool = '',
    [switch]$UserOnly,
    [switch]$NonInteractive,
    [switch]$ConfirmLegacy,
    [string[]]$ScanPaths = @()
)

$ErrorActionPreference = 'Stop'

try {
    [Console]::InputEncoding  = New-Object System.Text.UTF8Encoding($false)
    [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
} catch { }
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# ---------- 工具函数 ----------
function Test-ValidVaultPath([string]$p) {
    if ([string]::IsNullOrWhiteSpace($p)) { return $false }
    $trimmed = $p.Trim()
    # 必须是 盘符:\目录名 格式；拦掉 G:vault 盘符相对路径，也拦掉 D:\ 盘符根目录
    if ($trimmed -notmatch '^[A-Za-z]:\\.+') { return $false }
    $normalized = $trimmed.TrimEnd('\')
    if ($normalized -match '^[A-Za-z]:$') { return $false }
    if ($normalized -match '[\x00-\x1F*?"<>|]') { return $false }
    return $true
}

function Get-LocalDrives {
    return @(Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^[A-Za-z]$' } |
        Sort-Object Name)
}

$created = New-Object System.Collections.ArrayList
function Get-VaultHash([string]$path) {
    $hash=[Security.Cryptography.SHA256]::Create()
    $stream=[IO.File]::OpenRead($path)
    try {return [BitConverter]::ToString($hash.ComputeHash($stream)).Replace('-','')}
    finally {$stream.Dispose();$hash.Dispose()}
}
function Write-Safe([string]$path, [string]$content) {
    if (Test-Path -LiteralPath $path) {return $false}
    $bytes = $utf8NoBom.GetBytes($content)
    $stream = [IO.File]::Open($path,'CreateNew','Write','None')
    try { $stream.Write($bytes,0,$bytes.Length) } finally { $stream.Dispose() }
    [void]$created.Add([ordered]@{path=$path.Substring($Vault.Length+1).Replace('\','/');sha256=(Get-VaultHash $path)})
    return $true
}
$exclude = '保险箱|凭证|密码|证件|私密|secret|password|credential|private|keystore|SteamLibrary|WeGameApps|node_modules|^\.git$'
function Measure-LocalTree([string]$root) {
    $stack = New-Object System.Collections.Stack
    $stack.Push($root)
    [long]$size = 0
    while ($stack.Count) {
        foreach ($child in Get-ChildItem -LiteralPath ($stack.Pop()) -Force -Attributes !ReparsePoint -ErrorAction SilentlyContinue) {
            if ($child.Name -match $exclude) {continue}
            if ($child.PSIsContainer) {$stack.Push($child.FullName)} else {$size += $child.Length}
        }
    }
    return $size
}

function Get-Cat([string]$n) {
    if ($n -match '下载|Download|迅雷|Thunder|BT|种子|磁力')                           { return '下载类' }
    if ($n -match 'cache|Cache|temp|Temp|缓存|回收|Recycle')                            { return '缓存' }
    if ($n -match '素材|图片|照片|视频|媒体|Photo|Video|Media|Picture|Music|音乐')      { return '媒体素材' }
    if ($n -match '项目|工作|作品|Project|Work|开发|Dev|代码|Code')                     { return '项目区' }
    if ($n -match '文档|资料|Doc|笔记|Note|书|Book')                                    { return '文档类' }
    if ($n -match '软件|工具|Tool|Soft|App|Program|安装|Setup')                         { return '软件类' }
    if ($n -match '桌面|Desktop')                                                       { return '桌面' }
    if ($n -match 'Windows|System|Program Files')                                       { return '系统区' }
    if ($n -match '游戏|Game|Steam|WeGame')                                             { return '游戏' }
    if ($n -match 'Users|用户')                                                         { return '用户目录' }
    return '其他'
}

function Add-CatIndex($rows) {
    $counter = @{}
    foreach ($r in $rows) {
        $c = Get-Cat $r.目录
        if (-not $counter.ContainsKey($c)) { $counter[$c] = 0 }
        $counter[$c]++
        $r | Add-Member -NotePropertyName 类别 -NotePropertyValue (('{0}-{1:00}' -f $c, $counter[$c])) -Force
    }
    return $rows
}

function Test-CanResume([string]$vaultPath) {
    $statePath = Join-Path $vaultPath '.bootstrap-state.json'
    if (-not (Test-Path -LiteralPath $statePath)) { return $false }
    try {
        if ((Get-Item -LiteralPath $statePath -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {return $false}
        $st = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($st.vault -ne $vaultPath) {return $false}
        if ($null -eq $st.schema_version) {
            if ($st.tool -match '^vault-bootstrap v1\.[01](\.\d+)?$' -and $st.files -and $st.createdAt) {
                if ($ConfirmLegacy) {return $true}
                Write-Host '旧版标识仅供识别。确认归属后显式传 -ConfirmLegacy 只补缺失文件，保留原标识。'
            }
            return $false
        }
        $id = [guid]::Empty
        return ($st.product -eq 'vault-bootstrap' -and $st.schema_version -eq 2 -and $st.mode -eq 'script' -and $st.version -eq 'v1.2.0' -and $st.bootstrap_status -eq 'in_progress' -and [guid]::TryParse([string]$st.vault_id,[ref]$id))
    } catch {
        return $false
    }
}

# ---------- 0. 采集参数（交互或命令行） ----------
$detectedDrives = Get-LocalDrives
$defaultDriveStr = ($detectedDrives | ForEach-Object { $_.Name.ToUpper() }) -join ''
if ([string]::IsNullOrWhiteSpace($defaultDriveStr)) { $defaultDriveStr = 'C' }

if (-not $NonInteractive) {
    Write-Host ''
    Write-Host '===== Vault Bootstrap v1.2.0 · 本地知识库搭建 =====' -ForegroundColor Cyan
    Write-Host '只读扫描，只在你指定的新目录里建文件，不碰已有文件。' -ForegroundColor DarkGray
    Write-Host ''

    if ([string]::IsNullOrWhiteSpace($Owner)) {
        $Owner = Read-Host '1/5 你想怎么被称呼？（直接回车默认「你」）'
    }
    if ([string]::IsNullOrWhiteSpace($Role)) {
        $Role = Read-Host '2/5 你现在主要在做什么？（如：电商运营 / 读研 / 找工作，可回车跳过）'
    }
    if ([string]::IsNullOrWhiteSpace($AITool)) {
        $AITool = Read-Host '3/5 你平时用哪个 AI 最多？（如：豆包 / ChatGPT / Cursor，可回车跳过）'
    }

    if ([string]::IsNullOrWhiteSpace($Drives) -and $ScanPaths.Count -eq 0) {
        Write-Host ''
        Write-Host '检测到本机有以下磁盘：' -ForegroundColor Cyan
        foreach ($d in $detectedDrives) {
            $freeGB = if ($null -ne $d.Free) { [math]::Round($d.Free / 1GB, 1) } else { 0 }
            Write-Host ("  {0}:\  剩余 {1} GB" -f $d.Name.ToUpper(), $freeGB)
        }
        while ($true) {
            $inputDrives = Read-Host "4/5 要扫描哪些盘？输入字母即可，如 CDE（直接回车默认 $defaultDriveStr）"
            if ([string]::IsNullOrWhiteSpace($inputDrives)) {
                $Drives = $defaultDriveStr
                break
            }
            $cleaned = ($inputDrives.ToUpper() -replace '[^A-Z]', '')
            if ($cleaned.Length -ge 1 -and $cleaned.Length -le 8) {
                $Drives = $cleaned
                break
            }
            Write-Host '  请输入 1-8 个盘符字母（例如 C 或 CDE）。' -ForegroundColor Yellow
        }
    }

    if (-not $UserOnly -and $ScanPaths.Count -eq 0 -and ($Drives.ToUpper() -replace '[^A-Z]', '') -eq 'C') {
        $ans = Read-Host '只扫 C 盘时，是否仅扫你的用户目录（跳过系统目录，几十秒完）？[Y/n，默认 Y]'
        if ([string]::IsNullOrWhiteSpace($ans) -or $ans -match '^[Yy]') {
            $UserOnly = $true
        }
    }

    if ([string]::IsNullOrWhiteSpace($Vault)) {
        $nonC = $detectedDrives | Where-Object { $_.Name.ToUpper() -ne 'C' } | Select-Object -First 1
        $suggestDrive = if ($nonC) { $nonC.Name.ToUpper() } else { 'C' }
        $suggestPath = "${suggestDrive}:\我的知识库"
        while ($true) {
            $inputVault = Read-Host "5/5 知识库想放在哪？给一个还没建过的新路径（例如 $suggestPath）"
            if (-not (Test-ValidVaultPath $inputVault)) {
                Write-Host "  路径格式不对：需要「盘符:\新目录名」，不能只填盘符根目录（如 ${suggestDrive}:\）。" -ForegroundColor Yellow
                continue
            }
            $cand = $inputVault.Trim().TrimEnd('\')
            $candRoot = $cand.Substring(0, 3)
            if (-not (Test-Path -LiteralPath $candRoot)) {
                Write-Host "  磁盘 $candRoot 不存在，请换一个本机已有的盘符。" -ForegroundColor Yellow
                continue
            }
            if (Test-Path -LiteralPath $cand) {
                if (Test-CanResume $cand) {
                    $resumeAns = Read-Host '  检测到上次未跑完的搭建记录。是否继续补全缺失文件（不覆盖已有）？[Y/n，默认 Y]'
                    if ([string]::IsNullOrWhiteSpace($resumeAns) -or $resumeAns -match '^[Yy]') {
                        $Vault = $cand
                        break
                    }
                    Write-Host '  已取消续跑，请换一个还没建过的新路径。' -ForegroundColor Yellow
                    continue
                } else {
                    Write-Host "  这个目录已经存在，且不是本脚本建的：$cand" -ForegroundColor Red
                    Write-Host "  为了不碰你已有的东西，请换一个还没建过的新路径，例如 ${cand}-$(Get-Date -Format 'yyyyMMdd')" -ForegroundColor Yellow
                    continue
                }
            }
            $Vault = $cand
            break
        }
    }
}

# ---------- 参数兜底与硬校验 ----------
if ([string]::IsNullOrWhiteSpace($Owner))  { $Owner  = '你' }
if ([string]::IsNullOrWhiteSpace($Role))   { $Role   = '暂未明确' }
if ([string]::IsNullOrWhiteSpace($AITool)) { $AITool = '暂未明确' }

foreach ($item in @(@('称呼', $Owner), @('身份', $Role), @('常用AI', $AITool))) {
    if ($item[1] -match '[\x00-\x08\x0B\x0C\x0E-\x1F]') {
        Write-Host "  [中止] $($item[0]) 含控制字符" -ForegroundColor Red
        throw "输入含控制字符：$($item[0])"
    }
}

if (-not (Test-ValidVaultPath $Vault)) {
    Write-Host ''
    Write-Host "  [中止] 路径格式不对：$Vault" -ForegroundColor Red
    Write-Host '         要像 D:\我的知识库 这样：盘符 + 冒号 + 反斜杠 + 新目录名' -ForegroundColor Yellow
    Write-Host ''
    Write-Host '  (下面会出现一行红色错误，那是正常的——说明已安全停止，没动任何文件)' -ForegroundColor DarkGray
    throw '已中止，未写入任何文件'
}
$Vault = [IO.Path]::GetFullPath($Vault.Trim()).TrimEnd('\')
$vaultDriveRoot = $Vault.Substring(0, 3)
if (-not (Test-Path -LiteralPath $vaultDriveRoot)) {
    Write-Host "  [中止] 目标磁盘不存在：$vaultDriveRoot" -ForegroundColor Red
    throw '目标磁盘不存在'
}

$DriveList = @()
if ($ScanPaths.Count -eq 0) {
    $cleanLetters = ($Drives.ToUpper() -replace '[^A-Z]', '')
    if ([string]::IsNullOrWhiteSpace($cleanLetters)) { $cleanLetters = $defaultDriveStr }
    foreach ($ch in $cleanLetters.ToCharArray()) {
        $letter = $ch.ToString()
        if ($DriveList -notcontains $letter) { $DriveList += $letter }
    }
    if ($DriveList.Count -eq 0) { throw '没解析出有效盘符' }
}

# ---------- 安全检查：目录已存在时，判断是否允许续跑 ----------
$probe=$Vault
while ($probe) {
    if (Test-Path -LiteralPath $probe) {
        if ((Get-Item -LiteralPath $probe -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {throw '不通过链接目录建库'}
        if ($probe -ne $Vault -and (Test-Path -LiteralPath (Join-Path $probe '.obsidian'))) {throw '不能在旧库内建库'}
    }
    $probe=Split-Path -Parent $probe
}
$StateFile = Join-Path $Vault '.bootstrap-state.json'
$IsResume = $false
if (Test-Path -LiteralPath $Vault) {
    if (Test-CanResume $Vault) {
        $IsResume = $true
        foreach ($rel in @('.bootstrap-state.json','.obsidian','00-入口','01-关于我','02-日记','03-生活','04-思考','05-项目','06-工具','07-系统','07-系统\01-资产地图','08-归档','09-收件箱','99-附件')) {
            $probe=Join-Path $Vault $rel
            if ((Test-Path -LiteralPath $probe) -and ((Get-Item -Force -LiteralPath $probe).Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw '发现链接，停止续跑'}
        }
        $originalStateHash=(Get-VaultHash $StateFile)
        $state=Get-Content -LiteralPath $StateFile -Raw -Encoding UTF8 | ConvertFrom-Json
        Write-Host '  [续跑] 上次没跑完。只补缺的文件，已经在的不覆盖，保留原件' -ForegroundColor Cyan
    } else {
        Write-Host ''
        Write-Host '  [中止] 这个目录已经存在，而且不是这个脚本上次建的：' -ForegroundColor Red
        Write-Host "         $Vault" -ForegroundColor Yellow
        Write-Host ''
        Write-Host '         为了不碰你已有的东西，我不会往里面写。' -ForegroundColor Yellow
        Write-Host "         请换一个还没建的路径，例如：${Vault}-$(Get-Date -Format 'yyyyMMdd')" -ForegroundColor Cyan
        Write-Host ''
        Write-Host '  (下面会出现一行红色错误，那是正常的——说明已安全停止，没动任何文件)' -ForegroundColor DarkGray
        throw '已中止，未写入任何文件'
    }
}

Write-Host ''
Write-Host "开始搭建：$Vault" -ForegroundColor Cyan
if ($ScanPaths.Count -gt 0) {
    Write-Host "扫描目录：$($ScanPaths -join ', ')" -ForegroundColor Cyan
} else {
    Write-Host "扫描盘符：$($DriveList -join ', ')" -ForegroundColor Cyan
}

if (-not $UserOnly -and $ScanPaths.Count -eq 0 -and $DriveList.Count -eq 1 -and $DriveList[0] -eq 'C') {
    Write-Host ''
    Write-Host '  [提示] 当前为整盘扫描 C 盘，预计 10-20 分钟，且部分系统目录会因权限被跳过。' -ForegroundColor Yellow
    Write-Host '         想快一点：按 Ctrl+C 停下，重跑时加上 -UserOnly 参数即可几十秒扫完用户目录。' -ForegroundColor Yellow
    Write-Host ''
}

# ---------- 1. 建骨架 ----------
$dirs = @(
    '00-入口',
    '01-关于我\00-身份卡',
    '01-关于我\01-档案',
    '02-日记',
    '03-生活',
    '04-思考',
    '05-项目\00-项目台账',
    '06-工具',
    '07-系统\00-总览',
    '07-系统\01-资产地图',
    '07-系统\02-磁盘清理',
    '07-系统\03-模板',
    '08-归档',
    '09-收件箱\00-说明',
    '99-附件'
)
New-Item -ItemType Directory -Force -Path $Vault | Out-Null
foreach ($d in $dirs) {
    New-Item -ItemType Directory -Force -Path (Join-Path $Vault $d) | Out-Null
}
Write-Host "[1/5] 骨架已建（$($dirs.Count) 个目录）" -ForegroundColor Green

if (-not $IsResume) {
    $state=[ordered]@{
        product='vault-bootstrap'
        version='v1.2.0'
        schema_version=2
        vault_id=[guid]::NewGuid().ToString()
        vault=$Vault
        mode='script'
        bootstrap_status='in_progress'
        verification='pending'
        createdAt=(Get-Date -Format 'o')
        tool='vault-bootstrap v1.2.0'
        files=@()
        managed_files=@()
    }
    $stream=[IO.File]::Open($StateFile,'CreateNew','Write','None')
    try {
        $bytes=$utf8NoBom.GetBytes(($state | ConvertTo-Json -Depth 5))
        $stream.Write($bytes,0,$bytes.Length)
    } finally { $stream.Dispose() }
    $originalStateHash=(Get-VaultHash $StateFile)
}

# ---------- 2. 预配置 Obsidian ----------
$obs = Join-Path $Vault '.obsidian'
if (Test-Path -LiteralPath $obs) {
    Write-Host '  [续跑] .obsidian 已存在，已有配置保持原样' -ForegroundColor DarkGray
} else {
    New-Item -ItemType Directory -Force -Path $obs | Out-Null
}

$appPath = Join-Path $obs 'app.json'
$appCfg = [ordered]@{
    attachmentFolderPath = '99-附件'
    alwaysUpdateLinks    = $true
    newLinkFormat        = 'shortest'
    useMarkdownLinks     = $false
    showUnsupportedFiles = $false
    fileSortOrder        = 'alphabetical'
} | ConvertTo-Json
Write-Safe $appPath $appCfg | Out-Null

$tplPath = Join-Path $obs 'templates.json'
$tplCfg = [ordered]@{ folder = '07-系统/03-模板' } | ConvertTo-Json
Write-Safe $tplPath $tplCfg | Out-Null

$corePath = Join-Path $obs 'core-plugins.json'
$coreCfg = [ordered]@{
    'file-explorer'   = $true
    'global-search'   = $true
    'switcher'        = $true
    'graph'           = $true
    'backlink'        = $true
    'outgoing-link'   = $true
    'tag-pane'        = $true
    'properties'      = $true
    'page-preview'    = $true
    'templates'       = $true
    'command-palette' = $true
    'outline'         = $true
    'word-count'      = $true
    'file-recovery'   = $true
} | ConvertTo-Json
Write-Safe $corePath $coreCfg | Out-Null

Write-Host '[2/5] Obsidian 配置已预置（打开即用，不用点设置）' -ForegroundColor Green

# ---------- 3. 只读扫描一级目录 ----------
$rows = @()
$skipped = 0

$scanTargets = @()
if ($ScanPaths.Count -gt 0) {
    foreach ($sp in $ScanPaths) {
        if (($sp -split '[\\/]') -match $exclude) {continue}
        if ((Test-Path -LiteralPath $sp) -and -not ((Get-Item -LiteralPath $sp).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            $lbl = if ($sp -match '^([A-Za-z]):') { $Matches[1].ToUpper() } else { 'DIR' }
            $scanTargets += [pscustomobject]@{ Label = $lbl; Root = $sp; IsUserOnlyC = $false }
        } else {
            Write-Host "  跳过 $sp（不存在）"
        }
    }
} else {
    foreach ($drv in $DriveList) {
        $root = "${drv}:\"
        if (-not (Test-Path -LiteralPath $root)) {
            Write-Host "  跳过 ${drv}:（不存在）"
            continue
        }
        $isUserC = ($UserOnly -and $drv -eq 'C')
        if ($isUserC) {
            $root = $env:USERPROFILE
            Write-Host "  [只扫用户目录模式] $root（跳过 AppData，那是缓存）" -ForegroundColor Cyan
        }
        $scanTargets += [pscustomobject]@{ Label = $drv; Root = $root; IsUserOnlyC = $isUserC }
    }
}

foreach ($t in $scanTargets) {
    $subs = @(Get-ChildItem -LiteralPath $t.Root -Directory -Force -Attributes !ReparsePoint -ErrorAction SilentlyContinue |
        Where-Object {
            $_.Name -notmatch $exclude -and $_.FullName -ne $Vault -and $_.Name -notin @('$RECYCLE.BIN', 'System Volume Information', '$Recycle.Bin', 'Recovery') -and
            -not ($t.IsUserOnlyC -and $_.Name -eq 'AppData')
        })
    Write-Host "  扫描 $($t.Label):（$($subs.Count) 个一级目录）..." -NoNewline
    $drvStart = Get-Date

    foreach ($item in $subs) {
        $bytes = 0
        try {
            $sum = Measure-LocalTree $item.FullName
            if ($sum) { $bytes = [int64]$sum }
        } catch {
            $skipped++
        }
        $rows += [pscustomobject]@{
            盘符 = $t.Label
            目录 = $item.Name
            字节 = $bytes
            GB   = [math]::Round($bytes / 1GB, 2)
            改于 = $item.LastWriteTime.ToString('yyyy-MM-dd')
            路径 = $item.FullName
        }
    }
    $elapsed = [math]::Round(((Get-Date) - $drvStart).TotalSeconds, 1)
    Write-Host " 完成（$($subs.Count) 个，${elapsed}s）"
}
Write-Host "[3/5] 扫描完成：$($rows.Count) 个一级目录$(if ($skipped -gt 0) { "，$skipped 个因权限跳过" })" -ForegroundColor Green

# ---------- 4. 生成本地目录职责表（存本机，保留真实目录名） ----------
$rows = @(Add-CatIndex ($rows | Sort-Object 字节 -Descending))
$now = Get-Date
$nowIso = $now.ToString('yyyy-MM-ddTHH:mm:sszzz')
$scanLabelText = if ($ScanPaths.Count -gt 0) { ($scanTargets | ForEach-Object { $_.Label } | Select-Object -Unique) -join ' ' } else { $DriveList -join ' ' }

$report = New-Object System.Text.StringBuilder
[void]$report.AppendLine('---')
[void]$report.AppendLine('title: 全盘目录职责表')
[void]$report.AppendLine('type: 盘点')
[void]$report.AppendLine('tags: [系统, 资产地图]')
[void]$report.AppendLine("date: $nowIso")
[void]$report.AppendLine("lastmod: $nowIso")
[void]$report.AppendLine('---')
[void]$report.AppendLine('')
[void]$report.AppendLine('# 全盘目录职责表')
[void]$report.AppendLine('')
[void]$report.AppendLine('> 自动生成，只读扫描，未改动个人原始资料。本文件存在本机，保留真实目录名；勿整篇外发。')
[void]$report.AppendLine('> 生成时间：' + $now.ToString('yyyy-MM-dd HH:mm'))
[void]$report.AppendLine('')
[void]$report.AppendLine('| 盘 | 目录 | 归类 | 体积 | 最后修改 |')
[void]$report.AppendLine('|---|---|---|---|---|')
foreach ($r in $rows) {
    $safeName = $r.目录 -replace '\|', '\|'
    [void]$report.AppendLine("| $($r.盘符) | $safeName | $($r.类别) | $($r.GB) GB | $($r.改于) |")
}
$reportPath = Join-Path $Vault '07-系统\01-资产地图\全盘目录职责表.md'
Write-Safe $reportPath $report.ToString() | Out-Null
Write-Host "[4/5] 报告已写：07-系统\01-资产地图\$(Split-Path $reportPath -Leaf)" -ForegroundColor Green

# ---------- 5. 生成入口页（第一屏放 L0 六条硬规则） ----------
$entryPath = Join-Path $Vault '00-入口\00-入口.md'
$entry = New-Object System.Text.StringBuilder
[void]$entry.AppendLine('---')
[void]$entry.AppendLine('title: 00-入口')
[void]$entry.AppendLine('type: 入口')
[void]$entry.AppendLine('tags: [入口, 导航]')
[void]$entry.AppendLine("date: $nowIso")
[void]$entry.AppendLine("lastmod: $nowIso")
[void]$entry.AppendLine('---')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('# 入口')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('## 工作流进度（AI 读到这里就知道下一步该带我做什么）')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('- [x] Stage 1 · 开箱建库与本机盘点')
[void]$entry.AppendLine('- [ ] Stage 2 · 身份注入（3 句话填实身份卡与事实库）')
[void]$entry.AppendLine('- [ ] Stage 3 · 写厚第 1 个真实项目（选 1 个活跃项目写成可交接厚档案）')
[void]$entry.AppendLine('- [ ] Stage 4 · 日常自动循环（前三阶段结束后选择记录方式）')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('写入模式：谨慎模式。可选日常模式（仅自动追加已核实的普通进度）或手动模式（明确要求才记）。新项目、敏感资料、删除和重构始终先确认。')
[void]$entry.AppendLine('## L0 · 硬规则（日常只读这六条）')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('1. **不碰系统盘** —— 缓存、备份、临时文件、新建项目优先落非系统盘')
[void]$entry.AppendLine('2. **文件名不改** —— 笔记靠 `[[文件名]]` 互相链接，改名即断链')
[void]$entry.AppendLine('3. **一个文件一个 H1**，`title` 等于文件名')
[void]$entry.AppendLine('4. **删之前先 Dry Run** —— 列清单、确认、归档或提交后再操作')
[void]$entry.AppendLine('5. **隐私分三档** —— 身份/住址/真实目录名出库前先脱敏，密码密钥永不入正文')
[void]$entry.AppendLine('6. **归属不明的内容先放 `09-收件箱`** —— 别硬塞进已有分区，每周花十分钟整理一次')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('> 建库时间：' + $now.ToString('yyyy-MM-dd') + ' ｜ 扫描范围：' + $scanLabelText)
[void]$entry.AppendLine('')
[void]$entry.AppendLine('## 现在里面有什么')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('| 文件 | 是什么 |')
[void]$entry.AppendLine('|---|---|')
[void]$entry.AppendLine('| 这张页 | 导航与 L0 硬规则，不知道干什么时回来看 |')
[void]$entry.AppendLine('| [[全盘目录职责表]]（`07-系统/01-资产地图/`） | 本机硬盘全貌：真实目录名、体积、最后修改时间 |')
[void]$entry.AppendLine('| `08-归档/搭建摘要.txt` | 建库快照（目录名已打码，可发给外部 AI） |')
[void]$entry.AppendLine('| `08-归档/搭建摘要-完整版.txt` | 建库快照（含真实目录名，仅留本机） |')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('**别的分区还是空的。** 这是故意的——空骨架 + 真内容，好过满骨架 + 假内容。')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('## 接下来可以做什么')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('| 你想 | 怎么做 |')
[void]$entry.AppendLine('|---|---|')
[void]$entry.AppendLine('| **让 AI 更懂你** | 跟 AI 说「帮我建身份卡」，十个问题生成一页 300 字自我介绍 |')
[void]$entry.AppendLine('| **让 AI 自己写库** | 把 `prompts/12-写库守则.md` 粘进你常用 AI 的配置文件 |')
[void]$entry.AppendLine('| **随手记点东西** | 打开 `09-收件箱` 新建笔记；或者手机装 Obsidian 配同步 |')
[void]$entry.AppendLine('| **整理某个项目** | 跟 AI 说「帮我整理 XX 项目」，扫目录、读文档、写成档案 |')
[void]$entry.AppendLine('| **清磁盘** | 跟 AI 说「盘满了有什么能删」，先 Dry Run 看清单，不替你删 |')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('## 库的结构')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('- `00-入口/` —— 你在这里')
[void]$entry.AppendLine('- `01-关于我/` —— 身份卡、档案、事实库')
[void]$entry.AppendLine('- `02-日记/` —— 日常记录')
[void]$entry.AppendLine('- `03-生活/` —— 居家与生活资料')
[void]$entry.AppendLine('- `04-思考/` —— 想清楚的事')
[void]$entry.AppendLine('- `05-项目/` —— 每个项目一个文件夹（含 `00-项目台账`）')
[void]$entry.AppendLine('- `06-工具/` —— 软件怎么用、装在哪')
[void]$entry.AppendLine('- `07-系统/` —— 系统总览、盘符索引、清理方案、模板')
[void]$entry.AppendLine('- `08-归档/` —— 流水、历史')
[void]$entry.AppendLine('- `09-收件箱/` —— 还没想好放哪的，先扔这')
[void]$entry.AppendLine('- `99-附件/` —— 粘贴的图片自动进这里')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('编号只用来排序，不用记。')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('## 这个库是怎么来的')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('用 `vault-bootstrap` v1.2.0 生成（github.com/a1016967486-lang/vault-bootstrap）。')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('## 用久了会长什么样')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('| 阶段 | 篇数 | 里面有什么 |')
[void]$entry.AppendLine('|---|---|---|')
[void]$entry.AppendLine('| 刚建完 | 3-5 篇 | 这张页 + 目录职责表 + 摘要 |')
[void]$entry.AppendLine('| 一个月 | 20-40 篇 | 加了日记、几个项目档案 |')
[void]$entry.AppendLine('| 一年 | 200+ 篇 | 项目档案、工具文档、思考笔记 |')
[void]$entry.AppendLine('')
[void]$entry.AppendLine('不用追进度。什么时候真需要查什么，什么时候再写。')

Write-Safe $entryPath $entry.ToString() | Out-Null
Write-Host '[5/5] 入口页已生成（含第一屏 L0 六条硬规则）' -ForegroundColor Green

# ---------- 6. 生成并打印摘要（发给 AI 的版本默认打码） ----------
$totalBytes = ($rows | Measure-Object 字节 -Sum).Sum
if (-not $totalBytes) { $totalBytes = 0 }
$totalGB = [math]::Round($totalBytes / 1GB, 1)
$top = @($rows | Select-Object -First 10)
$empty = @($rows | Where-Object { $_.字节 -eq 0 })

$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('===== 搭建摘要（把这段贴回给 AI）=====')
[void]$sb.AppendLine('（目录名默认打码。真实目录名在本机 07-系统\01-资产地图\全盘目录职责表.md 与 08-归档\搭建摘要-完整版.txt）')
[void]$sb.AppendLine("称呼：$Owner")
[void]$sb.AppendLine("身份：$Role")
[void]$sb.AppendLine("常用AI：$AITool")
[void]$sb.AppendLine('库位置：（在你的电脑上，路径已隐藏）')
[void]$sb.AppendLine("扫描范围：$scanLabelText")
[void]$sb.AppendLine("一级目录总数：$($rows.Count)")
if ($skipped -gt 0) { [void]$sb.AppendLine("权限跳过：$skipped 个") }
[void]$sb.AppendLine("合计体积：$totalGB GB")
[void]$sb.AppendLine('')
[void]$sb.AppendLine('--- 体积前 10 ---')
foreach ($r in $top) {
    [void]$sb.AppendLine("$($r.盘符):\$($r.类别)  $($r.GB) GB  ($($r.改于))")
}
[void]$sb.AppendLine('')
[void]$sb.AppendLine('--- 空目录（0 字节）---')
[void]$sb.AppendLine("共 $($empty.Count) 个")
foreach ($e in ($empty | Select-Object -First 15)) {
    [void]$sb.AppendLine("$($e.盘符):\$($e.类别)")
}
[void]$sb.AppendLine('')
[void]$sb.AppendLine('===== 摘要结束 =====')

$summaryText = $sb.ToString()
$summaryPath = Join-Path $Vault '08-归档\搭建摘要.txt'
Write-Safe $summaryPath $summaryText | Out-Null

# 完整版（含真实目录名），只存本机
$fullSb = New-Object System.Text.StringBuilder
[void]$fullSb.AppendLine('===== 搭建摘要 · 完整版（含真实目录名，别直接发给外部 AI）=====')
[void]$fullSb.AppendLine("库位置：$Vault")
[void]$fullSb.AppendLine("合计体积：$totalGB GB")
[void]$fullSb.AppendLine('')
[void]$fullSb.AppendLine('--- 体积前 10（真实名字）---')
foreach ($r in $top) {
    [void]$fullSb.AppendLine("$($r.盘符):\$($r.目录)  [$($r.类别)]  $($r.GB) GB  ($($r.改于))")
}
$fullPath = Join-Path $Vault '08-归档\搭建摘要-完整版.txt'
Write-Safe $fullPath $fullSb.ToString() | Out-Null

Write-Host ''
if ($state.schema_version -eq 2) {
    if ((Get-VaultHash $StateFile) -ne $originalStateHash) {throw '状态已改变，请核实'}
    $state.managed_files=@($state.managed_files | Where-Object {$_.path -notin $created.path})+@($created)
    $state.files=@($state.managed_files | ForEach-Object {$_.path} | Sort-Object -Unique)
    $state.bootstrap_status='completed'
    $tempState=$StateFile+'.'+[guid]::NewGuid().ToString()+'.tmp'
    [IO.File]::WriteAllText($tempState,($state | ConvertTo-Json -Depth 5),$utf8NoBom)
    [IO.File]::Replace($tempState,$StateFile,([NullString]::Value))
}
Write-Host '===== 完成 =====' -ForegroundColor Cyan
Write-Host "库已建在：$Vault"
Write-Host '打开 00-入口\00-入口.md 就能看见怎么用'
Write-Host ''
Write-Host $summaryText
