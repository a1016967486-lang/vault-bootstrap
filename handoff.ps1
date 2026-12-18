# ===== Vault Bootstrap v1.2.0 · 一键换 AI 交接包 =====
# 只读读取你的知识库，把「L0 硬规则 + 可选身份卡 + 指定项目档案」自动脱敏后拼成一段交接上下文，
# 直接写入 Windows 剪贴板。切到豆包 / DeepSeek / Kimi / ChatGPT 按 Ctrl+V 即可接着干活。
# 安全承诺：全程只读，不修改/不改动库里任何文件，不联网，默认自动脱敏敏感信息与本机路径。

param(
    [string]$Vault = '',
    [string]$Project = '',
    [switch]$KeepPaths,
    [switch]$IncludeIdentity,
    [switch]$NoClipboard,
    [string]$OutFile = '',
    [switch]$NonInteractive
)

$ErrorActionPreference = 'Stop'

try {
    [Console]::InputEncoding  = New-Object System.Text.UTF8Encoding($false)
    [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
} catch { }
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# ---------- 工具函数 ----------
function Get-DetectedObsidianVault {
    $cfgPath = Join-Path $env:APPDATA 'obsidian\obsidian.json'
    if (-not (Test-Path -LiteralPath $cfgPath)) { return '' }
    try {
        $raw = [System.IO.File]::ReadAllText($cfgPath, [System.Text.Encoding]::UTF8)
        $json = $raw | ConvertFrom-Json
        if ($null -eq $json.vaults) { return '' }
        $best = $null
        foreach ($prop in $json.vaults.PSObject.Properties) {
            $v = $prop.Value
            if ($v.path -and (Test-Path -LiteralPath $v.path)) {
                if ($null -eq $best -or ($v.open -eq $true) -or ($v.ts -gt $best.ts)) {
                    $best = $v
                }
            }
        }
        if ($best) { return [string]$best.path }
    } catch { }
    return ''
}

function Strip-Frontmatter([string]$text) {
    $norm = $text -replace "`r`n", "`n"
    if ($norm -match '^---\n[\s\S]*?\n---\n*') {
        return $norm.Substring($Matches[0].Length).Trim()
    }
    return $norm.Trim()
}

function Get-FrontmatterField([string]$text, [string]$field) {
    $norm = $text -replace "`r`n", "`n"
    if ($norm -match '^---\n([\s\S]*?)\n---') {
        $fm = $Matches[1]
        if ($fm -match "(?m)^${field}:\s*(.+?)\s*$") {
            return $Matches[1].Trim().Trim('"').Trim("'")
        }
    }
    return ''
}

function Extract-L0Section([string]$entryText) {
    $body = Strip-Frontmatter $entryText
    $lines = $body -split "`n"
    $startIdx = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^##\s+L0') {
            $startIdx = $i
            break
        }
    }
    if ($startIdx -lt 0) { return '' }
    $endIdx = $lines.Count
    for ($j = $startIdx + 1; $j -lt $lines.Count; $j++) {
        if ($lines[$j] -match '^##\s+' -or $lines[$j].Trim() -eq '---') {
            $endIdx = $j
            break
        }
    }
    return (($lines[$startIdx..($endIdx - 1)]) -join "`n").Trim()
}

function Protect-SensitiveText([string]$text, [bool]$maskPaths, [hashtable]$stats) {
    $result = $text -replace "`r`n", "`n"

    # 1. 含 [敏感] 标记的表格行或列表行脱敏
    $lines = $result -split "`n"
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '\[敏感\]') {
            if ($lines[$i] -match '^(\|\s*[^|]+\|\s*)([^|]+)(\|.*)$') {
                $lines[$i] = $Matches[1] + '[已脱敏] ' + $Matches[3]
            } elseif ($lines[$i] -match '^([^：:]+[：:]\s*)(.+)$') {
                $lines[$i] = $Matches[1] + '[已脱敏]'
            } else {
                $lines[$i] = '[已脱敏敏感行]'
            }
            $stats.SensitiveLines++
        }
    }
    $result = $lines -join "`n"

    # 2. 常见 API Key / Token 模式
    $keyMatches = [regex]::Matches($result, '(?<![A-Za-z0-9])(sk-[A-Za-z0-9_-]{16,}|ghp_[A-Za-z0-9]{20,}|gho_[A-Za-z0-9]{20,}|AIza[0-9A-Za-z_-]{30,})')
    if ($keyMatches.Count -gt 0) {
        $stats.Secrets += $keyMatches.Count
        $result = [regex]::Replace($result, '(?<![A-Za-z0-9])(sk-[A-Za-z0-9_-]{16,}|ghp_[A-Za-z0-9]{20,}|gho_[A-Za-z0-9]{20,}|AIza[0-9A-Za-z_-]{30,})', '[密钥已脱敏]')
    }

    # 3. 18 位中国大陆身份证号
    $idMatches = [regex]::Matches($result, '(?<!\d)[1-9]\d{5}(19|20)\d{2}(0[1-9]|1[0-2])(0[1-9]|[12]\d|3[01])\d{3}[\dXx](?!\d)')
    if ($idMatches.Count -gt 0) {
        $stats.PersonalIds += $idMatches.Count
        $result = [regex]::Replace($result, '(?<!\d)[1-9]\d{5}(19|20)\d{2}(0[1-9]|1[0-2])(0[1-9]|[12]\d|3[01])\d{3}[\dXx](?!\d)', '[证件号已脱敏]')
    }

    # 4. 11 位中国大陆手机号
    $phoneMatches = [regex]::Matches($result, '(?<!\d)1[3-9]\d{9}(?!\d)')
    if ($phoneMatches.Count -gt 0) {
        $stats.Phones += $phoneMatches.Count
        $result = [regex]::Replace($result, '(?<!\d)1[3-9]\d{9}(?!\d)', '[手机号已脱敏]')
    }

    # 5. 邮箱地址
    $emailMatches = [regex]::Matches($result, '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}')
    if ($emailMatches.Count -gt 0) {
        $stats.Emails += $emailMatches.Count
        $result = [regex]::Replace($result, '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}', '[邮箱已脱敏]')
    }

    # 6. 本机 Windows 绝对路径（如 C:\Users\xxx\... 或 D:\作品\...）
    if ($maskPaths) {
        $pathRegex = '[A-Za-z]:\\[^\s`"''<>|\)\],；;，。]+'
        $pathMatches = [regex]::Matches($result, $pathRegex)
        if ($pathMatches.Count -gt 0) {
            $stats.Paths += $pathMatches.Count
            $result = [regex]::Replace($result, $pathRegex, '[本机路径]')
        }
    }

    return $result
}

function Find-ProjectNotes([string]$vaultPath) {
    $projRoot = Join-Path $vaultPath '05-项目'
    if (-not (Test-Path -LiteralPath $projRoot)) { return @() }
    $list = @()
    $subDirs = @(Get-ChildItem -LiteralPath $projRoot -Directory -Force -ErrorAction SilentlyContinue | Sort-Object Name)
    foreach ($d in $subDirs) {
        if ($d.Name -match '^00-') { continue }
        $mdFiles = @(Get-ChildItem -LiteralPath $d.FullName -File -Filter '*.md' -Force -ErrorAction SilentlyContinue | Sort-Object Name)
        if ($mdFiles.Count -eq 0) { continue }
        # 优先选与目录去编号后同名的文件，否则取第一个
        $cleanDir = $d.Name -replace '^\d+-', ''
        $main = $mdFiles | Where-Object { $_.BaseName -eq $cleanDir -or $_.BaseName -eq $d.Name } | Select-Object -First 1
        if ($null -eq $main) { $main = $mdFiles[0] }
        $raw = [System.IO.File]::ReadAllText($main.FullName, [System.Text.Encoding]::UTF8)
        $status = Get-FrontmatterField $raw 'status'
        if ([string]::IsNullOrWhiteSpace($status)) { $status = '未标状态' }
        $list += [pscustomobject]@{
            Name      = $main.BaseName
            Folder    = $d.Name
            Path      = $main.FullName
            Status    = $status
            SizeKB    = [math]::Round($main.Length / 1KB, 1)
            LastWrite = $main.LastWriteTime.ToString('yyyy-MM-dd')
        }
    }
    return $list
}

# ---------- 1. 确定知识库路径 ----------
if ([string]::IsNullOrWhiteSpace($Vault)) {
    $detected = Get-DetectedObsidianVault
    if ($NonInteractive) {
        $Vault = $detected
    } else {
        Write-Host ''
        Write-Host '===== Vault Bootstrap v1.2.0 · 一键换 AI 交接包 =====' -ForegroundColor Cyan
        Write-Host '只读打包 L0 规则 + 可选身份卡 + 指定项目，自动脱敏后写入剪贴板。' -ForegroundColor DarkGray
        Write-Host ''
        $hint = if ($detected) { "（回车默认使用检测到的库：$detected）" } else { '（如 D:\我的知识库）' }
        while ($true) {
            $ans = Read-Host "请输入知识库路径 $hint"
            if ([string]::IsNullOrWhiteSpace($ans) -and $detected) {
                $Vault = $detected
                break
            }
            $cand = $ans.Trim().Trim('"').TrimEnd('\')
            if (-not [string]::IsNullOrWhiteSpace($cand) -and (Test-Path -LiteralPath $cand)) {
                $Vault = $cand
                break
            }
            Write-Host "  路径不存在：$cand，请重新输入。" -ForegroundColor Yellow
        }
    }
}

$Vault = $Vault.Trim().Trim('"').TrimEnd('\')
if ([string]::IsNullOrWhiteSpace($Vault) -or -not (Test-Path -LiteralPath $Vault)) {
    throw "知识库路径不存在：$Vault"
}

# ---------- 2. 选择要交接的项目 ----------
$projects = @(Find-ProjectNotes $Vault)
$selectedProject = $null

if (-not [string]::IsNullOrWhiteSpace($Project)) {
    $selectedProject = $projects | Where-Object { $_.Name -eq $Project -or $_.Folder -eq $Project -or $_.Name -like "*$Project*" } | Select-Object -First 1
    if ($null -eq $selectedProject) {
        throw "在 05-项目 下找不到匹配项目：$Project"
    }
} elseif (-not $NonInteractive) {
    Write-Host ''
    Write-Host '可交接的项目列表：' -ForegroundColor Cyan
    Write-Host '  [0] 仅交接「L0 规则 + 可选身份卡 + 项目台账总览」（不挑单个项目）'
    for ($i = 0; $i -lt $projects.Count; $i++) {
        $p = $projects[$i]
        Write-Host ("  [{0}] {1,-18} 状态:{2,-6}  {3,5} KB  (改于 {4})" -f ($i + 1), $p.Name, $p.Status, $p.SizeKB, $p.LastWrite)
    }
    Write-Host ''
    while ($true) {
        $pick = Read-Host "请选择编号（0-$($projects.Count)，默认 0）"
        if ([string]::IsNullOrWhiteSpace($pick) -or $pick -eq '0') {
            $selectedProject = $null
            break
        }
        $num = 0
        if ([int]::TryParse($pick, [ref]$num) -and $num -ge 1 -and $num -le $projects.Count) {
            $selectedProject = $projects[$num - 1]
            break
        }
        Write-Host "  请输入 0 到 $($projects.Count) 之间的数字。" -ForegroundColor Yellow
    }

    if (-not $KeepPaths) {
        $kp = Read-Host '是否隐藏本机盘符路径（例如 G:\... 替换为 [本机路径]）？[Y/n，默认 Y 隐藏]'
        if ($kp -match '^[Nn]') { $KeepPaths = $true }
    }
}

# ---------- 3. 拼装交接上下文（绝对不碰 02-凭证） ----------
$stats = @{
    SensitiveLines = 0
    Secrets        = 0
    PersonalIds    = 0
    Phones         = 0
    Emails         = 0
    Paths          = 0
}
$maskPaths = -not $KeepPaths

$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('# 项目交接包（来自本地 Markdown 知识库）')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('> 请直接作为新接手的 AI 助手阅读以下上下文，**不要**让我从头解释背景。')
[void]$sb.AppendLine('> 你回复的第一件事：用 3 句话确认你理解的「当前进度、主要卡点、下一步」，然后问我今天从哪一步开工。')
[void]$sb.AppendLine('> 每次帮我做完一阶段工作后，请在末尾附一段简短的 **「待写回知识库的更新摘要」**（进度 / 关键决定 / 新待办），方便我存回笔记。')
[void]$sb.AppendLine('')

# 3.1 L0 硬规则
$entryPath = Join-Path $Vault '00-入口\00-入口.md'
$l0Block = ''
if (Test-Path -LiteralPath $entryPath) {
    $entryRaw = [System.IO.File]::ReadAllText($entryPath, [System.Text.Encoding]::UTF8)
    $l0Block = Extract-L0Section $entryRaw
}
if ([string]::IsNullOrWhiteSpace($l0Block)) {
    $l0Block = "## L0 · 硬规则`n`n1. 文件名不改（双链依赖）`n2. 一个文件一个 H1，title 等于文件名`n3. 删前先 Dry Run 列清单确认`n4. 隐私分三档，不编造未知事实（未知标 [待确认]）`n5. 说话直接、给数字、不客套"
}
[void]$sb.AppendLine((Protect-SensitiveText $l0Block $maskPaths $stats))
[void]$sb.AppendLine('')

# 3.2 身份卡（仅读 01-关于我\00-身份卡，绝不触碰 02-凭证 与完整档案）
$idCardDir = Join-Path $Vault '01-关于我\00-身份卡'
$idCardFound = $false
if ($IncludeIdentity -and (Test-Path -LiteralPath $idCardDir)) {
    $idFile = Get-ChildItem -LiteralPath $idCardDir -File -Filter '*.md' -Force -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($idFile) {
        $idRaw = Strip-Frontmatter ([System.IO.File]::ReadAllText($idFile.FullName, [System.Text.Encoding]::UTF8))
        [void]$sb.AppendLine('---')
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine('## 关于我（身份卡）')
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine((Protect-SensitiveText $idRaw $maskPaths $stats))
        [void]$sb.AppendLine('')
        $idCardFound = $true
    }
}

# 3.3 项目内容 或 项目台账总览
[void]$sb.AppendLine('---')
[void]$sb.AppendLine('')
if ($null -ne $selectedProject) {
    $projRaw = Strip-Frontmatter ([System.IO.File]::ReadAllText($selectedProject.Path, [System.Text.Encoding]::UTF8))
    [void]$sb.AppendLine("## 当前交接项目：$($selectedProject.Name)（状态：$($selectedProject.Status)）")
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine((Protect-SensitiveText $projRaw $maskPaths $stats))
    [void]$sb.AppendLine('')
} else {
    $ledgerPath = Join-Path $Vault '05-项目\00-项目台账\项目台账.md'
    if (Test-Path -LiteralPath $ledgerPath) {
        $ledgerRaw = Strip-Frontmatter ([System.IO.File]::ReadAllText($ledgerPath, [System.Text.Encoding]::UTF8))
        [void]$sb.AppendLine('## 当前全部项目总览（项目台账）')
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine((Protect-SensitiveText $ledgerRaw $maskPaths $stats))
        [void]$sb.AppendLine('')
    } else {
        [void]$sb.AppendLine('## 当前项目列表')
        [void]$sb.AppendLine('')
        foreach ($p in $projects) {
            [void]$sb.AppendLine("- **$($p.Name)**（状态：$($p.Status)，更新：$($p.LastWrite)）")
        }
        [void]$sb.AppendLine('')
    }
}

$bundle = $sb.ToString().TrimEnd() + "`n"
$charCount = $bundle.Length
$estTokens = [math]::Ceiling($charCount * 0.7)

$bundle = [regex]::Replace($bundle,'(?im)^.*(密码|证件号|密钥|私钥|凭证|api[_ -]?key|password|access[_ -]?token|secret|\[敏感\]).*$','[敏感行已省略]')
Write-Host '默认不含身份卡，-IncludeIdentity 仅供本人明确选择。仅作项目交接，发送前人工复核路径、私聊和个人信息。'
# ---------- 4. 输出到剪贴板 / 可选文件 ----------
if (-not [string]::IsNullOrWhiteSpace($OutFile)) {
    if (Test-Path -LiteralPath $OutFile) {throw "输出文件已存在，请指定新路径"}
    [System.IO.File]::WriteAllText($OutFile, $bundle, $utf8NoBom)
    Write-Host "已写入文件：$OutFile" -ForegroundColor Cyan
}

if (-not $NoClipboard) {
    try {
        Set-Clipboard -Value $bundle
        Write-Host ''
        Write-Host '===== 交接包已复制到剪贴板 =====' -ForegroundColor Green
    } catch {
        Write-Host "[提示] 写入剪贴板失败：$($_.Exception.Message)" -ForegroundColor Yellow
    }
} else {
    Write-Host ''
    Write-Host '===== 交接包已生成（未写剪贴板）=====' -ForegroundColor Green
}

$targetLabel = if ($selectedProject) { "项目「$($selectedProject.Name)」" } else { '项目总览（台账）' }
Write-Host "打包范围：L0 硬规则 + $(if ($idCardFound) { '身份卡' } else { '未包含身份卡' }) + $targetLabel"
Write-Host "体积估算：$charCount 字符（约 $estTokens token）"

$maskSummary = @()
if ($stats.SensitiveLines -gt 0) { $maskSummary += "敏感行 $($stats.SensitiveLines) 处" }
if ($stats.Secrets -gt 0)        { $maskSummary += "密钥 $($stats.Secrets) 处" }
if ($stats.PersonalIds -gt 0)    { $maskSummary += "证件号 $($stats.PersonalIds) 处" }
if ($stats.Phones -gt 0)         { $maskSummary += "手机号 $($stats.Phones) 处" }
if ($stats.Emails -gt 0)         { $maskSummary += "邮箱 $($stats.Emails) 处" }
if ($stats.Paths -gt 0)          { $maskSummary += "本机路径 $($stats.Paths) 处" }
if ($maskSummary.Count -gt 0) {
    Write-Host ("隐私脱敏：" + ($maskSummary -join '、')) -ForegroundColor Yellow
} else {
    Write-Host '隐私脱敏：未命中需脱敏项（已自动跳过 02-凭证 目录）' -ForegroundColor DarkGray
}

Write-Host ''
Write-Host '下一步：切到豆包 / DeepSeek / Kimi / ChatGPT，直接按 Ctrl+V 发送即可。' -ForegroundColor Cyan
