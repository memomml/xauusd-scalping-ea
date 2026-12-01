@echo off
title AlwaysOnTrendScalperEA + Telegram Controller (24/7 VPS Launcher)
setlocal

echo ==================================================
echo   AlwaysOnTrendScalperEA v3.1 + Telegram Bot
echo ==================================================

if not exist "%~dp0tg_config.bat" (
    echo Creating tg_config.bat... Please edit it with your Token and Chat ID.
    (
        echo set "TG_BOT_TOKEN=YOUR_BOT_TOKEN_HERE"
        echo set "TG_CHAT_ID=YOUR_CHAT_ID_HERE"
    ) > "%~dp0tg_config.bat"
    notepad "%~dp0tg_config.bat"
)

call "%~dp0tg_config.bat"

for /d %%D in ("%APPDATA%\MetaQuotes\Terminal\*") do (
    if exist "%%D\MQL5\Files" set "MT5_FILES_DIR=%%D\MQL5\Files"
)

if "%MT5_FILES_DIR%"=="" (
    echo [ERROR] MT5 MQL5\Files folder not found! Open MT5 once first.
    pause
    exit /b 1
)

echo [1/2] Starting MetaTrader 5...
start "" "C:\Program Files\MetaTrader 5\terminal64.exe"

echo [2/2] Starting Telegram Controller (@Memofx_bot)...
python "%~dp0tg_controller.py"
pause
