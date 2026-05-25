@echo off
cd /d "%~dp0"
echo === Gwansang Face Analysis Server ===
echo.
echo Working dir: %CD%
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0server.ps1"
echo.
echo === Server stopped ===
pause
