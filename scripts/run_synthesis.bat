@echo off
cd /d "%~dp0\.."
if "%~1"=="" (
    powershell -ExecutionPolicy Bypass -File synthesis\run_synthesis.ps1
) else (
    powershell -ExecutionPolicy Bypass -File synthesis\run_synthesis.ps1 -Liberty "%~1"
)
exit /b %errorlevel%
