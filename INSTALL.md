# Vault Bootstrap · AI 全自动建库执行规范（v0.9.1）

> 本文件是给 **AI 助手 / Agent** 直接读取并一跑到底执行的唯一真源规范（兼容**豆包桌面版**、**Antigravity**、**Cursor**、**Claude Code**、**Codex**、**DSH**）。
> 读到本文件后，**立即从头到尾一次性执行完以下 4 个阶段，不要停下来向用户反问或等待确认**。

---

## 全局红线（必须严格遵守）

1. **零提问、一跑到底**：除非用户首条消息里已经指定了自定义路径或称呼，否则直接按下方默认策略连续执行完所有阶段，最后一次性输出交付回执。
2. **绝不删改任何已有文件**：只允许向**尚不存在的新目录**写入；若目标目录已存在，自动顺延 `_2` / `_3` 绝不覆盖。
3. **优先非 C 盘**：自动挑选**可用空间最大的非 C 盘**（D/E/F/G...），绝不擅自建在 `C:\Users\...\Documents`（仅当电脑只有 C 盘时才放 `%USERPROFILE%\我的知识库`）。
4. **绝不让用户下载未知 `.bat` / `.ps1`、绝不提权、绝不强迫创建智能体**：全程优先使用你自带的本机只读扫描与新建目录/文件工具完成；**官方软件仅授权自动下载并免提权静默安装 Obsidian（必选项）**。
5. **禁止编造填充**：不知道的个人信息一律写「暂未明确」。

---

## 执行路径自适应（先判断自身能力与系统，选对应分支）

- **情况 A（Windows 本机 AI，能读写本机文件/目录，如豆包桌面版、Antigravity、Cursor、Claude Code、Codex、DSH）**：直接执行下方 **阶段 1 → 阶段 4**。
- **情况 B（纯网页版 AI，完全没有操作本机硬盘的工具）**：直接告知用户「当前网页版无法操作本地硬盘」，并给用户国内加速 ZIP 链接 `https://gh-proxy.com/https://github.com/a1016967486-lang/vault-bootstrap/archive/refs/heads/main.zip`，让他下载解压后双击里面的 `点我开始.bat` 选 `1` 即可。
- **情况 C（当前是 macOS / Linux 系统）**：提示本规范的自动扫盘、盘符选址与 `.bat` 兜底仅面向 Windows；若用户继续，直接在 `~/Documents/我的知识库`（已存在则顺延 `_2` / `_3`）按下方 **阶段 2 → 阶段 3** 建齐相同的 15 个目录、`.obsidian` 配置与 7 篇起手笔记（跳过 Windows 盘符扫描），完成后按阶段 4 回报即可。

---

## 阶段 1：只读扫盘与自动选址（总耗时上限 20 秒）

1. 只读获取本机所有磁盘盘符、总容量与可用空间，并按以下防超时边界统计目录体积（无权限或**单个目录扫描超过 5 秒**立即停止该目录统计并标「大型目录（略过细扫）」，整个阶段 1 超过 20 秒直接收尾，严禁提权）：
   - **C 盘**：**只扫描当前用户目录（`%USERPROFILE%`）下的一级目录**，跳过 `AppData`、`Windows`、`Program Files`、`ProgramData`（绝不整盘递归扫 C 盘）；
   - **非 C 盘（`D:`–`Z:`）**：只读统计一级目录（按占用取前 15，记录体积 + 最近修改日期），显式跳过软链/挂载点（`ReparsePoint`）、`$RECYCLE.BIN`、`System Volume Information`、`WindowsApps`、`node_modules`、`.git`；遇到 `WeGameApps`、`SteamLibrary`、`Program Files`、`Program Files (x86)` 等大型游戏/软件目录若 5 秒内未统计完直接标「大型软件/游戏目录」跳过，绝不硬等。
2. 自动确定知识库路径 `$Vault`：
   - 若用户指定了路径 → 使用用户路径；
   - 否则在所有可用空间 > 1 GB 的非 C 盘（`D:`–`Z:`）中选**剩余空间最大**的盘，定为 `<盘符>:\我的知识库`（仅 C 盘时用 `%USERPROFILE%\我的知识库`）；
   - 若该路径已存在 → 自动尝试 `<盘符>:\我的知识库_2`、`_3`……直到找到尚不存在的新目录。

---

## 阶段 2：一次性建齐标准 9 分区骨架与 `.obsidian` 预配置

在 `$Vault` 下严格创建以下 **15 个目录**（不要自创杂乱一级目录，严格遵守「目录不混排」——有子目录的层不放同级零散文件）：

- `00-入口`
- `01-关于我\00-身份卡`
- `01-关于我\01-档案`
- `02-日记`
- `03-生活`
- `04-思考`
- `05-项目\00-项目台账`
- `06-工具`
- `07-系统\00-总览`
- `07-系统\01-资产地图`
- `07-系统\02-磁盘清理`
- `07-系统\03-模板`
- `08-归档`
- `09-收件箱\00-说明`
- `99-附件`

同时在 `$Vault\.obsidian\` 下预生成 3 个最小配置 JSON（让用户装好 Obsidian 打开即用；**不要预生成 `workspace.json` 和 `appearance.json`**）：
- `.obsidian\app.json`：`attachmentFolderPath` 为 `"99-附件"`、`alwaysUpdateLinks: true`、`newLinkFormat: "shortest"`、`useMarkdownLinks: false`、`showUnsupportedFiles: false`、`fileSortOrder: "alphabetical"`。
- `.obsidian\templates.json`：`folder` 为 `"07-系统/03-模板"`。
- `.obsidian\core-plugins.json`：开启 `file-explorer`、`global-search`、`switcher`、`graph`、`backlink`、`outgoing-link`、`tag-pane`、`properties`、`page-preview`、`templates`、`command-palette`、`outline`、`word-count`、`file-recovery`。

---

## 阶段 3：一次性写入 7 篇规范起手文件

所有 `.md` 文件统一要求：**UTF-8 编码**、顶部带 YAML frontmatter（`title` 与文件名完全一致、`type`、`tags` 1–3 个、`date` 为今天日期）、**全文恰好 1 个 H1**、未知个人信息写「暂未明确」。

### 文件 1：`00-入口\00-入口.md`
- frontmatter：`title: 00-入口`、`type: 索引`、`tags: [入口, 规范]`
- 第一屏置顶写入 **L0 六条硬规则**：
  1. **不碰 C 盘**：缓存、临时文件、新建项目优先落非系统盘。
  2. **文件名不改**：笔记靠 `[[文件名]]` 互联，改名必先改全库引用。
  3. **格式底线**：恰好 1 个 H1、`frontmatter.title` 等于文件名、`type`/`tags` 齐全、目录不混排。
  4. **删前先 Dry Run**：删任何笔记或磁盘文件前必先列清单（路径 / 大小 / 修改时间 / 入链数）并经人工确认；绝不删有入链的笔记。
  5. **隐私分三档**：对外分享先脱敏真实身份与本机路径；绝不读碰凭证或密码文件。
  6. **新东西先进 `09-收件箱`**：判断不了归属不硬塞。
- 紧接着写入 **7 条自动写库触发器**（表格）：
  - 做完项目进度 → `05-项目\<项目名>\<项目名>.md`（同步 `[[项目台账]]`）
  - 说了新个人事实 → `01-关于我\01-档案\事实库.md`
  - 做了关键决定 → 对应项目档案「决策记录」节
  - 解决工具配置 → `06-工具\<工具名>.md`
  - 做完磁盘清理或路径迁移 → `07-系统\02-磁盘清理\` + `[[00-系统总览]]`
  - 想清一件事 → `04-思考\<标题>.md`
  - 说「记一下」→ 判断不了归属先进 `09-收件箱`
- 下方附 9 分区导航表（含 `99-附件`）与双链入口：`[[00-身份卡]]`、`[[事实库]]`、`[[项目台账]]`、`[[00-系统总览]]`、`[[全盘目录职责表]]`、`[[收件箱说明]]`。

### 文件 2：`01-关于我\00-身份卡\00-身份卡.md`
- frontmatter：`title: 00-身份卡`、`type: 档案`、`tags: [关于我, 身份卡]`
- 列出 5 栏：「称呼 / 当前主业 / 常用工具 / 当前重点目标 / 沟通偏好」，用户未提供的项全部写「暂未明确」，文末链接 `[[事实库]]`、`[[00-入口]]`。

### 文件 3：`01-关于我\01-档案\事实库.md`
- frontmatter：`title: 事实库`、`type: 档案`、`tags: [关于我, 事实]`
- 写明「原子事实唯一真源，一条一行（`- [类别] 内容`），不在别处重复写」，预留空列表占位，文末链接 `[[00-身份卡]]`、`[[00-入口]]`。

### 文件 4：`05-项目\00-项目台账\项目台账.md`
- frontmatter：`title: 项目台账`、`type: 索引`、`tags: [项目, 索引]`
- 空的项目总表模板（列：项目 / 状态 / 下一步 / 入口），文末相关链接 `[[00-入口]]`。

### 文件 5：`07-系统\00-总览\00-系统总览.md`
- frontmatter：`title: 00-系统总览`、`type: 索引`、`tags: [系统, 磁盘]`
- 写入阶段 1 实测的全机盘符容量与可用空间表，链接 `[[全盘目录职责表]]`、`[[00-入口]]`。

### 文件 6：`07-系统\01-资产地图\全盘目录职责表.md`
- frontmatter：`title: 全盘目录职责表`、`type: 资产`、`tags: [系统, 资产]`
- 写入阶段 1 实测的各盘前 15 大一级目录表（列：盘符 / 目录名 / 体积 / 最近修改 / 用途标「待补充」；C 盘仅列用户目录项），链接 `[[00-系统总览]]`。

### 文件 7：`09-收件箱\00-说明\收件箱说明.md`
- frontmatter：`title: 收件箱说明`、`type: 说明`、`tags: [收件箱, 规范]`
- 说明所有临时想法、未归类资料先放此处，每周清理一次，链接 `[[00-入口]]`。

---

## 阶段 3.5：本地开发 AI 专属附加动作（豆包桌面版跳过此步）

**仅当你本身是带常驻规则层的本地开发 AI 工具时执行**（绝不覆盖已有规则，同名文件写 `.new`）：
- **Antigravity**：把 L0 六条硬规则 + 7 条触发器 + `$Vault` 路径写入 `%USERPROFILE%\.gemini\config\rules\vault-bootstrap-l0.md`（带 `trigger: always_on`）。
- **Cursor**：写入当前工作区 `.cursor\rules\vault-bootstrap-l0.mdc`（带 `alwaysApply: true`）。
- **Claude Code**：写入 `%USERPROFILE%\.claude\CLAUDE.md`（或工作区 `CLAUDE.md`）。
- **Codex / Cline / WorkBuddy**：写入当前工作区 `AGENTS.md`。
- 若本机已安装 `git`：在 `$Vault` 内执行 `git init && git add . && git commit -m "init: vault-bootstrap v0.9.1"` 留基线快照。

*(如果你是**豆包桌面版**，直接跳过阶段 3.5，**不要让用户建智能体**。)*

---

## 阶段 3.8：必装 Obsidian 并自动挂库打开（全平台必执行，不可降级为「可选」）

**目标：让人人开箱即用 Obsidian，不需要手动找官网、不需要手动选文件夹。**

1. **先检测是否已安装 Obsidian**：
   - Windows：依次检查注册表卸载项（`HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*` 与 `HKLM:\...` 中 `DisplayName -like '*Obsidian*'`）、开始菜单 `Obsidian.lnk`，以及 `%LOCALAPPDATA%\Programs\obsidian\Obsidian.exe`、`%LOCALAPPDATA%\Obsidian\Obsidian.exe`、`<$Vault所在盘>:\Obsidian\Obsidian.exe`；
   - macOS：检查 `/Applications/Obsidian.app`。
   - 若已安装，记下可执行路径并直接跳到第 3 步。
2. **未安装则自动下载并免提权静默安装（Windows）**：
   - 国内加速直链（失败回退 GitHub 官方源）：`https://gh-proxy.com/https://github.com/obsidianmd/obsidian-releases/releases/download/v1.15.1/Obsidian-1.15.1.exe`
   - 下载到 **非 C 盘** 路径（如 `<$Vault所在盘>:\Obsidian-1.15.1.exe`，仅 C 盘时放 `%USERPROFILE%\Downloads\Obsidian-1.15.1.exe`），确认文件大于 50 MB；
   - 执行用户级静默安装（NSIS 免管理员权限、绝不提权）：`& "<安装包路径>" /S /D=<$Vault所在盘>:\Obsidian`（注意 `/D=` 必须放最后且路径不带空格与引号；仅 C 盘时直接 `& "<安装包路径>" /S`）；
   - 若直下失败且本机可用 `winget`，回退 `winget install --id Obsidian.Obsidian -e --silent --accept-source-agreements --accept-package-agreements`；
   - 安装结束后确认 `Obsidian.exe` 已落盘存在。
3. **自动把 `$Vault` 注册进 Obsidian 并直接打开**：
   - 读取 `%APPDATA%\obsidian\obsidian.json`（macOS 为 `~/Library/Application Support/obsidian/obsidian.json`；文件不存在则新建 `{"vaults":{}}`）；
   - **绝不覆盖已有其他仓库**：若 `vaults` 中尚无 `path` 等于 `$Vault` 的条目，增量写入一条 16 位随机小写十六进制 key：`{"path": "<$Vault>", "ts": <当前毫秒时间戳>, "open": true}`，以 UTF-8 无 BOM 写回；
   - 启动 `Obsidian.exe`，让用户直接看到已经打开的 `$Vault` 界面。
4. **权限受限时的兜底（仍按必装交付）**：
   - 仅当当前 AI 沙箱策略禁止下载或执行 `.exe` 时，必须如实说明原因，优先把已下载的安装包本机路径（或国内加速直链）置顶标注为 **「必做最后一步：双击安装 Obsidian（约 10 秒，免管理员权限）」**，并说明已提前完成 `obsidian.json` 挂库，装完打开即可直接进入 `$Vault`。

---

## 阶段 4：自检并输出最终交付回执

1. 自检确认：全部 15 个目录、`.obsidian` 3 份配置与 7 篇 `.md` 均已落盘、每篇恰好 1 个 H1、frontmatter `title` 与文件名一致、0 混排、0 断链，且已完成 Obsidian 检测/安装与 `obsidian.json` 挂库。
2. 一次性向用户汇报（控制在 15 行以内，直接给数字，不客套）：
   - **知识库路径**：`$Vault`（已建 15 个目录 + `.obsidian` 预配置 / 7 篇规范笔记，0 混排、0 断链）
   - **Obsidian 状态（必装）**：汇报已自动装好的路径并已自动打开 `$Vault`（若受沙箱限制未能执行 `.exe`，置顶给出安装包路径/国内直链与「双击安装，装完即自动进入 `$Vault`」必做提示）
   - **磁盘概览**：各盘可用空间 + 占空间前 3 的目录（仅报数字）
   - **怎么用**：以后开新对话或换任何 AI，只要说一句「先读 `$Vault\00-入口\00-入口.md`」即可接续干活，**不需要配置智能体**。
