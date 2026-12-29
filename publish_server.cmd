@echo off
setlocal
cd /d "%~dp0"

where python >nul 2>nul
if errorlevel 1 (
    echo Python 3 is required. Install it from https://www.python.org/downloads/windows/
    pause
    exit /b 1
)

python -u "%~dp0publish_server.py" %*
set "EXITCODE=%ERRORLEVEL%"
echo.
if not "%EXITCODE%"=="0" echo Publish failed (exit code %EXITCODE%).
pause
exit /b %EXITCODE%
