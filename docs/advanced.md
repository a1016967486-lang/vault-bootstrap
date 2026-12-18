# 进阶使用 · v1.2.0

- 已有工程可选 [有文档](../templates/01-项目-有文档.md) 或 [仅代码](../templates/02-项目-只代码.md) 档案模板。只记录已核实的内容。
- [迁移旧对话](../prompts/10-记忆迁移-一次性.md) 前先核实隐私边界，分批对照，不整库上传。飞书等渠道按需单独授权。
- Windows 用 `audit.ps1 -Vault <库路径>` 做只读结构检查。结果中模板、同名文件和自定义讲稿需要人工复核。
- 只有明确选择时才运行 `install-rules.ps1`。先确认具体目标文件，重名时查看 .new 后手动合并。
- 维护者在仓库根运行 `.\scripts\build.ps1` 后执行 `.\scripts\build.ps1 -CheckOnly`。QUICKSTART.md 由源文件生成，不手改。
