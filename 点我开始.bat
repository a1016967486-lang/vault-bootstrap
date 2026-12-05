@echo off
chcp 65001 >nul
cd /d "%~dp0"
title Vault Bootstrap v1.0.4

:menu
cls
echo.
echo  ============================================================
echo     Vault Bootstrap v1.0.4  ·  个人本地知识库一键工具箱
echo     全程本机只读/新建，不删改任何旧文件，不联网上传
echo  ============================================================
echo.
echo   [1] 第一次建知识库（回答 5 个问题，自动扫盘并生成目录与笔记）
echo   [2] 安装写库守则（支持豆包桌面版 / Antigravity / Cursor / Claude / Codex）
echo   [3] 换 AI 一键交接（选一个项目，自动脱敏打包进剪贴板，Ctrl+V 贴给新 AI）
echo   [4] 知识库一键体检（只读检查断链、标题、标签、混排与孤儿笔记）
echo   [0] 退出
echo.
set "PICK="
set /p "PICK=请输入数字编号并回车（默认 1）: "
if "%PICK%"=="" set "PICK=1"

if "%PICK%"=="1" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0bootstrap.ps1"
    echo.
    pause
    goto menu
)
if "%PICK%"=="2" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install-rules.ps1"
    echo.
    pause
    goto menu
)
if "%PICK%"=="3" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0handoff.ps1"
    echo.
    pause
    goto menu
)
if "%PICK%"=="4" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0audit.ps1"
    echo.
    pause
    goto menu
)
if "%PICK%"=="0" exit /b 0

echo.
echo  无效选项，请输入 0 到 4。
timeout /t 2 >nul
goto menu
