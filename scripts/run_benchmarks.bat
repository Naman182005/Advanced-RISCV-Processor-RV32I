@echo off
cd /d "%~dp0\.."
where python >nul 2>nul
if errorlevel 1 (
    echo ERROR: python not found on PATH
    exit /b 2
)
python scripts\regress.py --group bench %*
if errorlevel 1 exit /b 1
python scripts\bench_report.py
exit /b %errorlevel%
