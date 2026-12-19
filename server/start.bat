@echo off
chcp 65001 >nul
cd /d %~dp0
echo ==========================================
echo  light_books 小说服务
echo  停止服务：按 Ctrl+C
echo ==========================================
python server.py
if errorlevel 1 (
    echo.
    echo 服务异常退出。请确认已安装 Python 3.10+，并在 PATH 中。
    pause
)
