# AI-INSTALL · 给本地 AI Agent 执行的一键建库协议（v0.5）

> 本文件面向能运行终端命令的本地 AI 工具（Antigravity / Claude Code / Cursor / Codex / DSH / OpenClaw）。
> 如果你是纯网页/桌面聊天 AI（如豆包桌面版、DeepSeek 网页、Kimi），没有本机命令执行权限，请改看 [`DOUBAO.md`](DOUBAO.md)。

---

## 执行原则（必守）

1. **绝不覆盖/删除用户的已有文件**：`bootstrap.ps1` 只向用户指定的**尚不存在的新目录**写入；`install-rules.ps1` 遇同名文件自动写 `.new` 不覆盖。
2. **优先落非系统盘**：若用户电脑有 D/E/F/G 盘，默认建议把知识库与本仓库都放在非 C 盘。
3. **禁止盲跑远程脚本**：不要执行 `irm ... | iex`；先下载到本地目录，再运行本地 `.ps1` 文件。
4. **当前仅支持 Windows（PowerShell 5.1+）**：若检测到是 macOS / Linux，直接告知暂未适配并按目录结构引导手动建文件夹。

---

## 标准 6 步安装流程

### 第 1 步：确认 2 个信息（一次问完，不要反复追问）

若用户在首条消息里已经给了这些信息，直接跳过提问进入第 2 步：
1. **知识库放哪**（给出本机真实盘符与可用空间供选，推荐非 C 盘的新目录，例如 `D:\我的知识库`）
2. **称呼与当前主要在做什么**（可选，如「老王，做跨境电商」；默认只扫 C 盘用户目录或用户指定的盘）

### 第 2 步：拉取仓库到本地（自带国内镜像兜底）

选择一个非 C 盘临时/工具目录（如 `D:\vault-bootstrap`，仅 C 盘时用 `$env:USERPROFILE\Downloads\vault-bootstrap`）：

```powershell
# 有 git 时优先 clone（打不开 github.com 自动切国内镜像）
git clone https://github.com/a1016967486-lang/vault-bootstrap.git "D:\vault-bootstrap"
# 国内直连超时时改用镜像：
# git clone https://gh-proxy.com/https://github.com/a1016967486-lang/vault-bootstrap.git "D:\vault-bootstrap"
```

如果本机没装 `git`，可直接下载 ZIP 解压：
- 国内加速：`https://gh-proxy.com/https://github.com/a1016967486-lang/vault-bootstrap/archive/refs/heads/main.zip`
- GitHub 原链：`https://github.com/a1016967486-lang/vault-bootstrap/archive/refs/heads/main.zip`

### 第 3 步：非交互建库与只读扫盘

使用 `-NonInteractive` 参数运行 `bootstrap.ps1`（不会卡在 `Read-Host`）：

```powershell
# 示例：只扫指定盘（如 D 盘），把库建在 D:\我的知识库
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\vault-bootstrap\bootstrap.ps1" `
  -NonInteractive `
  -Vault "D:\我的知识库" `
  -Drives "D" `
  -Owner "用户称呼" `
  -Role "主业/方向" `
  -AITool "当前AI工具名"
```

> 若只想快速体验（10–60 秒，仅扫 C 盘用户目录），把 `-Drives "D"` 换成 `-UserOnly`。

### 第 4 步：把 L0 写库守则装进你自己的自动加载层

按你所属的 AI 工具，用对应 `-Target` 运行 `install-rules.ps1`：

| 你是哪个 AI | 运行命令 |
|---|---|
| **Antigravity** | `powershell -NoProfile -ExecutionPolicy Bypass -File "D:\vault-bootstrap\install-rules.ps1" -NonInteractive -Vault "D:\我的知识库" -Target antigravity` |
| **Claude Code** | `powershell -NoProfile -ExecutionPolicy Bypass -File "D:\vault-bootstrap\install-rules.ps1" -NonInteractive -Vault "D:\我的知识库" -Target claude` |
| **Cursor** | `powershell -NoProfile -ExecutionPolicy Bypass -File "D:\vault-bootstrap\install-rules.ps1" -NonInteractive -Vault "D:\我的知识库" -Target cursor -TargetDir "<工作区根目录>"` |
| **Codex / Cline / WorkBuddy** | `powershell -NoProfile -ExecutionPolicy Bypass -File "D:\vault-bootstrap\install-rules.ps1" -NonInteractive -Vault "D:\我的知识库" -Target agents -TargetDir "<工作区根目录>"` |
| **豆包桌面版 / 其他** | `powershell -NoProfile -ExecutionPolicy Bypass -File "D:\vault-bootstrap\install-rules.ps1" -NonInteractive -Vault "D:\我的知识库" -Target doubao` |

### 第 5 步：初始化 Git 基线快照（本机有 git 时执行）

```powershell
if (Get-Command git -ErrorAction SilentlyContinue) {
    git -C "D:\我的知识库" init
    git -C "D:\我的知识库" add .
    git -C "D:\我的知识库" commit -m "init: vault-bootstrap v0.5"
}
```

### 第 6 步：运行只读体检并向用户汇报

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "D:\vault-bootstrap\audit.ps1" -Vault "D:\我的知识库"
```

向用户汇报 4 条结果即可（简明给数字，不长篇科普）：
1. 知识库已建好路径与生成文件数；
2. L0 写库守则已写入的具体规则文件路径（下次开新对话自动生效）；
3. `audit.ps1` 体检结果（断链数、格式告警数）；
4. 提示用户可用 Obsidian 打开该文件夹，以后换网页 AI 时运行 `点我开始.bat` 选 `3` 即可一键脱敏交接。
