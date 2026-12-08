# AI-INSTALL · 给本地 AI Agent 执行的 4 阶段安装协议（v1.1）

> 本文件面向能运行终端命令的本地 AI 工具（Antigravity / Claude Code / Cursor / Codex / DSH / OpenClaw）。
> 原则：**默认全自动从头跑到尾，不中途停下来反问**（除非用户消息里显式指定了自定义路径/称呼，否则直接自动选可用空间最大的非 C 盘新目录落地）。

---

## 执行原则（必守）

1. **零停顿自动跑完**：用户发出安装指令后，连续完成以下 6 步并输出最终交付回执，不要分多轮反问。
2. **绝不覆盖/删除已有文件**：目标路径若已存在，自动顺延 `_2` / `_3`；`install-rules.ps1` 遇同名文件自动写 `.new` 不覆盖。
3. **优先落非系统盘**：自动选剩余空间最大的非 C 盘建 `<盘符>:\我的知识库`（仅 C 盘时用 `$env:USERPROFILE\我的知识库`）；仓库临时目录也落非 C 盘。
4. **禁止盲跑 `irm | iex`**：先拉取/下载到本地再执行本地 `.ps1` 脚本。
5. **Windows / macOS 双平台**：Windows 跑下方 PowerShell 流程；macOS / Linux 直接按 [`INSTALL.md`](INSTALL.md) 的 macOS 分支执行（默认 `~/我的知识库`，不需要 Docker、不需要向量库）。

---

## 全自动 6 步执行流程

### 第 1 步：自动确定非 C 盘路径（不提问）

```powershell
# 自动挑可用空间最大的非 C 盘（仅 C 盘时回退用户目录）
$nonC = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Name -match '^[D-Z]$' -and $_.Free -gt 1GB } | Sort-Object Free -Descending | Select-Object -First 1
$baseDrive = if ($nonC) { "$($nonC.Name):" } else { $env:USERPROFILE }
$vaultPath = Join-Path $baseDrive '我的知识库'
$idx = 2
while (Test-Path -LiteralPath $vaultPath) {
    $vaultPath = Join-Path $baseDrive "我的知识库_$idx"
    $idx++
}
$repoDir = Join-Path $baseDrive 'vault-bootstrap'
```

*(如果用户在首条消息里已经指定了路径、称呼、主业或扫描盘符，直接使用用户指定值。)*

### 第 2 步：拉取仓库到本地（自带国内镜像兜底）

```powershell
if (-not (Test-Path -LiteralPath $repoDir)) {
    git clone https://github.com/a1016967486-lang/vault-bootstrap.git $repoDir
    if ($LASTEXITCODE -ne 0) {
        git clone https://gh-proxy.com/https://github.com/a1016967486-lang/vault-bootstrap.git $repoDir
    }
}
```

若本机无 `git`，下载国内加速 ZIP 解压到 `$repoDir`：
`https://gh-proxy.com/https://github.com/a1016967486-lang/vault-bootstrap/archive/refs/heads/main.zip`

### 第 3 步：非交互建库与只读扫盘

```powershell
$scanArgs = if ($nonC) { @('-Drives', $nonC.Name) } else { @('-UserOnly') }
powershell -NoProfile -ExecutionPolicy Bypass -File "$repoDir\bootstrap.ps1" `
  -NonInteractive `
  -Vault $vaultPath `
  @scanArgs `
  -Owner "暂未明确" `
  -Role "暂未明确" `
  -AITool "本地AI"
```

### 第 4 步：自动把 L0 写库守则装进你自己的自动加载层

按你自身所属工具直接执行对应 `-Target`（不询问）：

| 你是哪个 AI | 运行命令 |
|---|---|
| **Antigravity** | `powershell -NoProfile -ExecutionPolicy Bypass -File "$repoDir\install-rules.ps1" -NonInteractive -Vault $vaultPath -Target antigravity` |
| **Claude Code** | `powershell -NoProfile -ExecutionPolicy Bypass -File "$repoDir\install-rules.ps1" -NonInteractive -Vault $vaultPath -Target claude` |
| **Cursor** | `powershell -NoProfile -ExecutionPolicy Bypass -File "$repoDir\install-rules.ps1" -NonInteractive -Vault $vaultPath -Target cursor -TargetDir "<当前工作区根目录>"` |
| **Codex / Cline / WorkBuddy** | `powershell -NoProfile -ExecutionPolicy Bypass -File "$repoDir\install-rules.ps1" -NonInteractive -Vault $vaultPath -Target agents -TargetDir "<当前工作区根目录>"` |

### 第 5 步：自动初始化 Git 基线快照（本机有 git 时）

```powershell
if (Get-Command git -ErrorAction SilentlyContinue) {
    git -C $vaultPath init
    git -C $vaultPath add .
    git -C $vaultPath commit -m "init: vault-bootstrap v1.1"
}
```

### 第 6 步：必装 Obsidian、自动挂库打开并运行只读体检

先按 [`INSTALL.md`](INSTALL.md) Stage 1.5 检测本机是否已装 Obsidian（兼容绿色版），并提前增量将 `$vaultPath` 注册进 `%APPDATA%\obsidian\obsidian.json`（不覆盖已有库）。若未装，自主多路接力安装 Windows 原生版 Obsidian（优先 `winget` → 其次联网寻找当前最快的国内原生 Windows `.exe` 高速源，单通道 15 秒测速 < 300 KB/s 立刻换下一路，下完 `/S /D=<盘符>:\Obsidian` 静默安装并启动；所有自动通道均失败时给出 `https://obsidian.md/download` 并停在这一关等用户回「装好了」）。然后运行只读体检：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$repoDir\audit.ps1" -Vault $vaultPath
```

最后一次性向用户汇报 4 条结果，并在末尾按 [`INSTALL.md`](INSTALL.md) 自动发起 **Stage 2 的 3 句话提问**（填厚身份卡与首个真实项目）：
1. 知识库最终路径与生成文件数；
2. Obsidian 自动安装与自动打开 `$vaultPath` 状态（若受权限限制则置顶给出必装安装包路径/国内直链）；
3. L0 写库守则已安装到的本地路径（下次开新对话自动生效）；
4. `audit.ps1` 体检结果（断链 / 格式告警数）与换网页 AI 时的交接命令 `handoff.ps1`。
