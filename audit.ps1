# ===== Vault Bootstrap v1.2.0 · 一键库体检 =====
# 全程只读扫描本地 Markdown 知识库，检查：
#   1. 断链（[[...]] 指向不存在的文件）
#   2. H1 异常（缺少或超过 1 个一级标题）
#   3. frontmatter.title 与文件名不一致
#   4. 缺少 type 或 tags 字段
#   5. 目录与笔记混排层
#   6. 孤儿笔记（零入链）与空目录
# 安全承诺：全程只读，不修改任何文件，不联网，默认跳过 01-关于我\02-凭证。

param(
    [string]$Vault = '',
    [switch]$CopyReport,
    [switch]$FailOnError,
    [switch]$NonInteractive
)

$ErrorActionPreference = 'Stop'

try {
    [Console]::InputEncoding  = New-Object System.Text.UTF8Encoding($false)
    [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
} catch { }
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)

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

# ---------- 1. 确定知识库路径 ----------
if ([string]::IsNullOrWhiteSpace($Vault)) {
    $detected = Get-DetectedObsidianVault
    if ($NonInteractive) {
        $Vault = $detected
    } else {
        Write-Host ''
        Write-Host '===== Vault Bootstrap v1.2.0 · 一键库体检 =====' -ForegroundColor Cyan
        Write-Host '只读扫描断链、格式、混排与孤儿笔记，不改动任何文件。' -ForegroundColor DarkGray
        Write-Host ''
        $hint = if ($detected) { "（回车默认：$detected）" } else { '（如 D:\我的知识库）' }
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

# ---------- 2. 收集文件索引（跳过 .git / .obsidian / .trash / 02-凭证） ----------
function Get-VaultTree([string]$root) {
    foreach ($node in Get-ChildItem -LiteralPath $root -Force -Attributes !ReparsePoint -ErrorAction Stop) {
        if ($node.Name -match '^(\.git|\.obsidian|\.trash)$|凭证|保险箱|密码|私密|证件|private|credential|password|secret|keystore') {continue}
        $node
        if ($node.PSIsContainer) {Get-VaultTree $node.FullName}
    }
}
$tree=@(Get-VaultTree $Vault)
$allFiles=@($tree | Where-Object {-not $_.PSIsContainer})

$targetIndex = @{}
$baseToRels = @{}
foreach ($f in $allFiles) {
    $rel = $f.FullName.Substring($Vault.Length + 1).Replace('\', '/')
    $relNoExt = $rel -replace '\.md$', ''
    $targetIndex[$f.Name] = $true
    $targetIndex[$f.BaseName] = $true
    $targetIndex[$rel] = $true
    $targetIndex[$relNoExt] = $true
    if ($f.Extension -ieq '.md') {
        if (-not $baseToRels.ContainsKey($f.BaseName)) { $baseToRels[$f.BaseName] = @() }
        $baseToRels[$f.BaseName] += $rel
    }
}

$mdFiles = @($allFiles | Where-Object { $_.Extension -ieq '.md' })
$totalBytes = ($mdFiles | Measure-Object Length -Sum).Sum
if (-not $totalBytes) { $totalBytes = 0 }

$brokenLinks = New-Object System.Collections.Generic.List[string]
$h1Issues    = New-Object System.Collections.Generic.List[string]
$titleIssues = New-Object System.Collections.Generic.List[string]
$metaIssues  = New-Object System.Collections.Generic.List[string]
$inLinkCount = @{}
foreach ($mf in $mdFiles) {
    $rel = $mf.FullName.Substring($Vault.Length + 1).Replace('\', '/')
    $inLinkCount[$rel] = 0
}

# ---------- 3. 逐篇扫描 Markdown ----------
foreach ($mf in $mdFiles) {
    $rel = $mf.FullName.Substring($Vault.Length + 1).Replace('\', '/')
    $baseName = $mf.BaseName
    $isTemplate = ($rel -match '^07-系统/03-模板/' -and $baseName -ne '00-模板说明')
    $raw = [System.IO.File]::ReadAllText($mf.FullName, [System.Text.Encoding]::UTF8) -replace "`r`n", "`n"

    # Frontmatter 检查（模板文件允许占位符，跳过 title/tags 严格校验）
    $fm = ''
    $bodyStartLine = 0
    $lines = $raw -split "`n"
    if ($lines.Count -ge 3 -and $lines[0].Trim() -eq '---') {
        $endFm = -1
        for ($i = 1; $i -lt $lines.Count; $i++) {
            if ($lines[$i].Trim() -eq '---') { $endFm = $i; break }
        }
        if ($endFm -gt 0) {
            $fm = ($lines[1..($endFm - 1)]) -join "`n"
            $bodyStartLine = $endFm + 1
        }
    }

    if (-not $isTemplate) {
        if ($fm -match '(?m)^type:[ \t]*项目[ \t]*$') {
            if ($fm -notmatch '(?m)^status:[ \t]*(进行中|长期|阻塞|搁置|已完成|未知)[ \t]*$') {$metaIssues.Add("$rel（项目 status 缺失或非法）")}
            if ($fm -match '(?m)^acceptance:' -and $fm -notmatch '(?m)^acceptance:[ \t]*(未测试|技术通过|待验收|部分通过|已验收|未通过|不适用)[ \t]*$') {$metaIssues.Add("$rel（acceptance 非法）")}
        }
        if ([string]::IsNullOrWhiteSpace($fm)) {
            $metaIssues.Add("$rel（缺少 frontmatter）")
        } else {
            if ($fm -match '(?m)^title:\s*(.+?)\s*$') {
                $tVal = $Matches[1].Trim().Trim('"').Trim("'")
                if ($tVal -ne $baseName) {
                    $titleIssues.Add("$rel（title='$tVal' != '$baseName'）")
                }
            } else {
                $titleIssues.Add("$rel（缺少 title 字段）")
            }
            $miss = @()
            if ($fm -notmatch '(?m)^type:\s*\S+') { $miss += 'type' }
            if ($fm -notmatch '(?m)^tags:\s*\S+') { $miss += 'tags' }
            if ($miss.Count -gt 0) {
                $metaIssues.Add("$rel（缺 $($miss -join ', ')）")
            }
        }
    }

    # H1 与双链扫描（跳过代码块与行内代码）
    $inFence = $false
    $h1Count = 0
    for ($i = $bodyStartLine; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($line -match '^`{3,}') {
            $inFence = -not $inFence
            continue
        }
        if ($inFence) { continue }
        if ($line -match '^#\s+\S') { $h1Count++ }

        # 去掉行内反引号再扫 wiki 链接，避免把文档示例 `[[文件名]]` 当成真链接
        $cleanLine = [regex]::Replace($line, '`[^`]+`', '')
        foreach ($m in [regex]::Matches($cleanLine, '\[\[([^\]\|#]+?)(?:#[^\]\|]*)?(?:\|[^\]]*)?\]\]')) {
            $target = $m.Groups[1].Value.Trim().TrimEnd('\')
            if ([string]::IsNullOrWhiteSpace($target) -or $target -match '\{\{') { continue }
            if (-not $targetIndex.ContainsKey($target)) {
                $brokenLinks.Add("$rel -> [[$target]]")
            } else {
                # 统计入链
                $normT = ($target.Replace('\', '/') -replace '\.md$', '')
                if ($inLinkCount.ContainsKey("$normT.md")) {
                    $inLinkCount["$normT.md"]++
                } elseif ($baseToRels.ContainsKey($normT)) {
                    foreach ($hitRel in $baseToRels[$normT]) {
                        if ($hitRel -ne $rel) { $inLinkCount[$hitRel]++ }
                    }
                }
            }
        }
    }
    if (-not $isTemplate -and $h1Count -ne 1) {
        $h1Issues.Add("$rel（H1 数量 = $h1Count）")
    }
}

# ---------- 4. 混排层与空目录扫描 ----------
$mixedDirs = New-Object System.Collections.Generic.List[string]
$emptyDirs = New-Object System.Collections.Generic.List[string]
$allDirs = @($tree | Where-Object {$_.PSIsContainer -and $_.FullName -notmatch '\\99-附件(\\|$)'})
foreach ($d in $allDirs) {
    $relDir = $d.FullName.Substring($Vault.Length + 1).Replace('\', '/')
    $childDirs = @(Get-ChildItem -LiteralPath $d.FullName -Directory -Force -ErrorAction SilentlyContinue)
    $childMds  = @(Get-ChildItem -LiteralPath $d.FullName -File -Filter '*.md' -Force -ErrorAction SilentlyContinue)
    $allChildren = @(Get-ChildItem -LiteralPath $d.FullName -Force -ErrorAction SilentlyContinue)
    if ($childDirs.Count -gt 0 -and $childMds.Count -gt 0) {
        $mixedDirs.Add("$relDir（$($childDirs.Count) 子目录 + $($childMds.Count) 散笔记）")
    }
    if ($allChildren.Count -eq 0) {
        $emptyDirs.Add($relDir)
    }
}

# ---------- 5. 孤儿笔记统计（排除入口、模板） ----------
$orphans = New-Object System.Collections.Generic.List[string]
foreach ($kv in ($inLinkCount.GetEnumerator() | Sort-Object Key)) {
    if ($kv.Value -eq 0 -and $kv.Key -notmatch '^00-入口/00-入口\.md$' -and $kv.Key -notmatch '^07-系统/03-模板/') {
        $orphans.Add($kv.Key)
    }
}

# ---------- 6. 输出体检报告 ----------
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('===== Vault Bootstrap · 库体检报告 =====')
[void]$sb.AppendLine("体检时间：$(Get-Date -Format 'yyyy-MM-dd HH:mm')")
[void]$sb.AppendLine("笔记总数：$($mdFiles.Count) 篇（$([math]::Round($totalBytes / 1KB, 1)) KB）")
[void]$sb.AppendLine('')
[void]$sb.AppendLine('| 指标 | 问题数 | 级别 |')
[void]$sb.AppendLine('|---|---:|---|')
[void]$sb.AppendLine("| 断链 | $($brokenLinks.Count) | 硬错误 |")
[void]$sb.AppendLine("| H1 异常（≠1） | $($h1Issues.Count) | 硬错误 |")
[void]$sb.AppendLine("| title 不一致 | $($titleIssues.Count) | 硬错误 |")
[void]$sb.AppendLine("| 元数据与项目状态 | $($metaIssues.Count) | 建议补齐 |")
[void]$sb.AppendLine("| 目录混排层 | $($mixedDirs.Count) | 结构建议 |")
[void]$sb.AppendLine("| 孤儿笔记（0 入链） | $($orphans.Count) | 提醒 |")
[void]$sb.AppendLine("| 空目录 | $($emptyDirs.Count) | 提醒 |")

function Append-Section($title, $items, [int]$limit = 20) {
    if ($items.Count -eq 0) { return }
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine("--- $title（共 $($items.Count) 项）---")
    $show = $items | Select-Object -First $limit
    foreach ($it in $show) { [void]$sb.AppendLine("- $it") }
    if ($items.Count -gt $limit) { [void]$sb.AppendLine("- ... 其余 $($items.Count - $limit) 项略") }
}

Append-Section '断链' $brokenLinks
Append-Section 'H1 异常' $h1Issues
Append-Section 'title 不一致' $titleIssues
Append-Section '元数据与项目状态' $metaIssues
Append-Section '目录混排层' $mixedDirs
Append-Section '孤儿笔记' $orphans 15
Append-Section '空目录' $emptyDirs 15

$reportText = $sb.ToString()
Write-Host ''
Write-Host $reportText

if ($CopyReport) {
    try {
        Set-Clipboard -Value $reportText
        Write-Host '体检报告已复制到剪贴板，可直接贴给 AI 逐项修复。' -ForegroundColor Cyan
    } catch { }
}

$hardErrors = $brokenLinks.Count + $h1Issues.Count + $titleIssues.Count
if ($hardErrors -eq 0) {
    Write-Host '结论：硬性指标全部通过（0 断链、0 H1 异常、0 title 不一致）。' -ForegroundColor Green
} else {
    Write-Host "结论：发现 $hardErrors 项硬错误，建议优先修复。" -ForegroundColor Red
    if ($FailOnError) { exit 1 }
}
