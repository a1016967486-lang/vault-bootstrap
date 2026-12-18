# 本地开发 AI 安装协议（v1.2.0）

先辨明用户意图。仅查看时不执行。已有库接入走 [USE.md](USE.md)，验收走 [VERIFY.md](VERIFY.md)，明确新建才完整读取 [INSTALL.md](INSTALL.md)。无法读完整规范就停止。原生路径执行 Stage 1，按用户选择继续。常驻规则和 Git 均需另外选择。

Windows 轻量备选：在已审阅源码目录运行 bootstrap.ps1，按 [手动流程](docs/manual-install.md) 操作。audit.ps1 只读体检。选择安装规则后方可调用 install-rules.ps1。不得把轻量骨架报告为 14 篇完整库。

仅用户选择 Git 且目录边界安全时，在目标新库限定文件建立本地基线，提交说明 `init: vault-bootstrap v1.2.0`。不自动上传。

先查本机原生客户端（Windows 含便携版，macOS 查 /Applications/Obsidian.app 和用户 Applications）。已装不重装。仅在用户允许安装且无需提权时，从 https://obsidian.md/download 官方渠道尝试一次。下载失败、明显停滞、受限或需要提权立即停止，不自动重试、不换第三方源、不阻塞文件交付。分别报告「库文件 / 原生客户端 / 注册 / 项目档案」。未装时标为部分完成，保留实际路径。给用户这句指引：

> 手动访问 https://obsidian.md/download 安装桌面版，打开 Obsidian → 打开文件夹作为库 → 选择刚才交付的库根目录（含 00-入口）。不用重新建库。
