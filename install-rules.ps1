# ===== Vault Bootstrap v1.2.0 · 一键安装写库守则 =====
# 把「L0 硬规则 + 自动写库触发守则」写入你本地 AI 工具的自动加载层（或复制到剪贴板给豆包桌面版），
# 让 AI 以后每次开新对话自动生效，干完活自觉同步你的知识库。
# 安全承诺：绝不覆盖已有规则文件（目标已存在时写到旁边 .new），不删改任何旧文件，不联网。

param(
    [string]$Vault = '',
    [ValidateSet('', 'antigravity', 'cursor', 'agents', 'claude', 'doubao', 'clipboard')]
    [string]$Target = '',
    [string]$TargetDir = '',
    [switch]$NonInteractive
)

$ErrorActionPreference = 'Stop'

try {
    [Console]::InputEncoding  = New-Object System.Text.UTF8Encoding($false)
    [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
} catch { }
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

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

function Write-Safe([string]$path, [string]$content) {
    $parent = Split-Path -Parent $path
    if (-not [string]::IsNullOrWhiteSpace($parent) -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    if (Test-Path -LiteralPath $path) {
        $side = $path + '.new'
        $n = 2
        while (Test-Path -LiteralPath $side) { $side = $path + ".new$n"; $n++ }
        [System.IO.File]::WriteAllText($side, $content, $utf8NoBom)
        Write-Host "  [保护] 目标已存在，未覆盖旧文件，已写到旁边：$side" -ForegroundColor Yellow
        Write-Host '         请自行核对后合并，避免冲掉你原有的规则。' -ForegroundColor Yellow
        return $side
    }
    [System.IO.File]::WriteAllText($path, $content, $utf8NoBom)
    Write-Host "  [已写入] $path" -ForegroundColor Green
    return $path
}

function Build-RuleBody([string]$vaultPath) {
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('# 本地 Markdown 知识库工作规则（L0）')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine("本地知识库路径：``$vaultPath``")
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('开新任务前先读 `00-入口\00-入口.md` 第一屏；需要动目录结构或删文件时，再按需读完整规范。')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('先读入口写入模式，默认谨慎模式（逐次确认）。日常模式仅自动追加已核实的常规记录，手动模式仅按明确要求写。所有模式下立项、敏感事实、改规则、删除重构均先确认。长任务同样受此限制。')
    [void]$sb.AppendLine('## 一、L0 六条硬规则（每次对话必守）')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('1. **不碰系统盘**：缓存、备份、临时文件、新建项目优先落非系统盘。')
    [void]$sb.AppendLine('2. **文件名不改**：笔记靠 `[[文件名]]` 互相链接，改名即断链；确需改名必先改全库引用。')
    [void]$sb.AppendLine('3. **格式底线**：一个文件恰好一个 H1，`frontmatter.title` 等于文件名，`type` 和 `tags` 齐全；目录不混排。')
    [void]$sb.AppendLine('4. **删前先 Dry Run**：删任何笔记或磁盘文件前，必先列清单（路径 / 大小 / 修改时间 / 入链数）、用户确认、归档或提交后再删；绝不删除有入链的笔记。')
    [void]$sb.AppendLine('5. **隐私分三档**：对外输出前必须脱敏真实身份、住址与本机路径；绝不读取或外发 `01-关于我\02-凭证` 及任何密钥文件。')
    [void]$sb.AppendLine('6. **归属不明的内容先放 `09-收件箱`**：判断不了归属时不要硬塞进已有分区。')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## 二、写入触发（按入口权限分级处理）')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('| 发生了 | 写什么 | 落到哪 |')
    [void]$sb.AppendLine('|---|---|---|')
    [void]$sb.AppendLine('| 做完一个项目的活 | 进度、卡点、下一步 | `05-项目\<项目名>\<项目名>.md`（同步检查项目台账） |')
    [void]$sb.AppendLine('| 用户说了新事实（换工作、搬家、新习惯、身体情况） | 一条，一行写完 | `01-关于我\01-档案\事实库.md`（唯一真源，不重复写） |')
    [void]$sb.AppendLine('| 做了关键决定（选型、放弃、改方向） | 决定 + 理由 | 对应项目档案的「决策记录」节 |')
    [void]$sb.AppendLine('| 解决/配置了一个工具用法 | 怎么装、怎么用、踩什么坑 | `06-工具\<工具名>.md` |')
    [void]$sb.AppendLine('| 做完磁盘清理、路径迁移或大软件目录变动 | 释放体积、新路径、最新磁盘水位 | `07-系统\02-磁盘清理\` 对应方案 + `07-系统\00-总览\00-系统总览.md` |')
    [void]$sb.AppendLine('| 想清楚一件事 | 经过 + 结论 | `04-思考\<标题>.md` |')
    [void]$sb.AppendLine('| 用户说「记一下」 | 原意记录，不编造 | 判断不了归属先进 `09-收件箱` |')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('**不写**：纯查询、闲聊（无人物/偏好事实）、不改变资产状态的一次性只读命令（磁盘清理、路径迁移属于资产变动，必须写进 `07-系统`）。')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## 三、写库流程')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('- **写之前先读**：更新已有文件必先读原文，在现有内容上增量补改，不整篇重写。')
    [void]$sb.AppendLine('- **改前留快照**：如库已启用 Git，大改前先留基线 commit；写完确认 0 断链再提交。')
    [void]$sb.AppendLine('- **禁止推测填充**：不知道的信息写「暂未明确」或标 `[待确认]`，绝不编造。')
    [void]$sb.AppendLine('- **长任务分批落盘**：超过 5 步或涉及 ≥5 个文件的任务，先在项目档案写分批勾选清单，每做完 1 批（≤5 项）立刻落盘并勾 `[x]`，中断后从清单断点续跑。')
    [void]$sb.AppendLine('- **写完只报一句**：「已写进 `[[文件名]]`」，不长篇复述。')
    return $sb.ToString()
}

# ---------- 1. 确定知识库路径 ----------
if ([string]::IsNullOrWhiteSpace($Vault)) {
    $detected = Get-DetectedObsidianVault
    if ($NonInteractive) {
        $Vault = $detected
    } else {
        Write-Host ''
        Write-Host '===== Vault Bootstrap v1.2.0 · 一键安装写库守则 =====' -ForegroundColor Cyan
        Write-Host '把写库守则装进 AI 的自动加载层（不覆盖已有文件，存在则写 .new）。' -ForegroundColor DarkGray
        Write-Host ''
        $hint = if ($detected) { "（回车默认：$detected）" } else { '（如 D:\我的知识库）' }
        while ($true) {
            $ans = Read-Host "1/2 你的知识库路径 $hint"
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

# ---------- 2. 选择目标 AI 工具 ----------
if ([string]::IsNullOrWhiteSpace($Target)) {
    if ($NonInteractive) { throw '非交互模式必须指定 -Target（antigravity / cursor / agents / claude / doubao / clipboard）' }
    Write-Host ''
    Write-Host '2/2 你主要用哪个 AI 工具？' -ForegroundColor Cyan
    Write-Host '  [1] 国内豆包桌面版 / 网页 AI（自动复制「豆包专属守则」到剪贴板，粘进豆包智能体即可）'
    Write-Host '  [2] Antigravity（写入全局规则 ~/.gemini/config/rules/vault-bootstrap-l0.md，全项目生效）'
    Write-Host '  [3] Cursor（写入指定工作区的 .cursor/rules/vault-bootstrap-l0.mdc，自动常驻生效）'
    Write-Host '  [4] Claude Code（写入全局 ~/.claude/CLAUDE.md 或指定工作区 CLAUDE.md）'
    Write-Host '  [5] Codex / Cline / WorkBuddy / 通用本地 AI（写入指定工作区的 AGENTS.md）'
    Write-Host ''
    while ($true) {
        $pick = Read-Host '请选择编号（1-5）'
        if ($pick -eq '1') { $Target = 'doubao'; break }
        if ($pick -eq '2') { $Target = 'antigravity'; break }
        if ($pick -eq '3') { $Target = 'cursor'; break }
        if ($pick -eq '4') { $Target = 'claude'; break }
        if ($pick -eq '5') { $Target = 'agents'; break }
        Write-Host '  请输入 1 到 5 之间的数字。' -ForegroundColor Yellow
    }
}

$ruleBody = Build-RuleBody $Vault

# ---------- 3. 执行安装 ----------
switch ($Target) {
    'antigravity' {
        $destDir = if (-not [string]::IsNullOrWhiteSpace($TargetDir)) { $TargetDir } else { Join-Path $env:USERPROFILE '.gemini\config\rules' }
        $destPath = Join-Path $destDir 'vault-bootstrap-l0.md'
        $agyContent = "---`ntrigger: always_on`ndescription: `"本地 Markdown 知识库 L0 硬规则与自动写库触发守则`"`n---`n`n" + $ruleBody
        $written = Write-Safe $destPath $agyContent
        Write-Host ''
        Write-Host '完成！Antigravity 下次开新对话会自动加载这份规则（左侧「自定义 → 规则」里可见）。' -ForegroundColor Cyan
    }
    'cursor' {
        if ([string]::IsNullOrWhiteSpace($TargetDir)) {
            if ($NonInteractive) { throw 'cursor 模式在非交互下必须指定 -TargetDir（工作区根目录）' }
            $TargetDir = (Read-Host '请输入 Cursor 工作区根目录（如 D:\我的项目）').Trim().Trim('"')
        }
        if (-not (Test-Path -LiteralPath $TargetDir)) { throw "目标目录不存在：$TargetDir" }
        $destDir = Join-Path $TargetDir '.cursor\rules'
        $destPath = Join-Path $destDir 'vault-bootstrap-l0.mdc'
        $curContent = "---`ndescription: `"本地 Markdown 知识库 L0 硬规则与自动写库触发守则`"`nalwaysApply: true`n---`n`n" + $ruleBody
        $written = Write-Safe $destPath $curContent
        Write-Host ''
        Write-Host '完成！Cursor 打开该工作区时会自动常驻加载这份 .mdc 规则。' -ForegroundColor Cyan
    }
    'agents' {
        if ([string]::IsNullOrWhiteSpace($TargetDir)) {
            if ($NonInteractive) { throw 'agents 模式在非交互下必须指定 -TargetDir' }
            $TargetDir = (Read-Host '请输入要放 AGENTS.md 的工作区根目录（如 G:\我的项目）').Trim().Trim('"')
        }
        if (-not (Test-Path -LiteralPath $TargetDir)) { throw "目标目录不存在：$TargetDir" }
        $destPath = Join-Path $TargetDir 'AGENTS.md'
        $written = Write-Safe $destPath $ruleBody
        Write-Host ''
        Write-Host '完成！Codex / Cline / WorkBuddy 打开该目录时会自动加载 AGENTS.md。' -ForegroundColor Cyan
    }
    'claude' {
        $destDir = if (-not [string]::IsNullOrWhiteSpace($TargetDir)) {
            $TargetDir
        } elseif ($NonInteractive) {
            Join-Path $env:USERPROFILE '.claude'
        } else {
            $ansDir = (Read-Host "要装到全局（回车默认 $env:USERPROFILE\.claude）还是某个项目目录？").Trim().Trim('"')
            if ([string]::IsNullOrWhiteSpace($ansDir)) { Join-Path $env:USERPROFILE '.claude' } else { $ansDir }
        }
        $destPath = Join-Path $destDir 'CLAUDE.md'
        $written = Write-Safe $destPath $ruleBody
        Write-Host ''
        Write-Host '完成！Claude Code 下次启动会自动读取 CLAUDE.md。' -ForegroundColor Cyan
    }
    'doubao' {
        $doubaoHeader = "你是我的本地 Markdown 知识库搭档。你无法直接修改我的硬盘文件，所以我做完事后，请按下面规则直接给我可复制粘贴的 Markdown 增量片段，并明确告诉我该放进哪个路径。`n`n"
        Set-Clipboard -Value ($doubaoHeader + $ruleBody)
        Write-Host ''
        Write-Host '===== 豆包/网页 AI「写库守则」已复制到剪贴板 =====' -ForegroundColor Green
        Write-Host '使用方式（二选一，不需要强制建智能体）：' -ForegroundColor Cyan
        Write-Host '  · 最简单：开新对话时直接按 Ctrl+V 发给豆包（或让豆包直接读 00-入口\00-入口.md）' -ForegroundColor White
        Write-Host '  · 可选进阶：在豆包桌面版「创建智能体」的指令框里粘贴保存，省去每次发规则' -ForegroundColor White
        Write-Host '  提示：以后换别的 AI 时运行 handoff.ps1（或点我开始.bat 选 3）即可一键脱敏交接！' -ForegroundColor DarkGray
    }
    'clipboard' {
        Set-Clipboard -Value $ruleBody
        Write-Host ''
        Write-Host '===== 写库守则已复制到剪贴板 =====' -ForegroundColor Green
        Write-Host '直接粘贴到豆包/ChatGPT 的「自定义指令」或 DSH 的 persona.prefix 即可。' -ForegroundColor Cyan
    }
}
