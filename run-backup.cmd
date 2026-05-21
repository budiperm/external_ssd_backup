@echo off
setlocal
set "SCRIPT_DIR=%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%backup.ps1"
echo.
echo Backup finished with exit code %ERRORLEVEL%.
pause
exit /b %ERRORLEVEL%
