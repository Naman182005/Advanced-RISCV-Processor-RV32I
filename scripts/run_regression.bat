@echo off
cd /d "%~dp0\.."
where python >nul 2>nul
if errorlevel 1 (
    echo ERROR: python not found on PATH
    exit /b 2
)
python scripts\regress.py --group default %*
if errorlevel 1 exit /b 1
exit /b %errorlevel%
