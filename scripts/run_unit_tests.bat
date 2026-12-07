@echo off

cd /d "%~dp0\.."
python scripts\regress.py --group original %*
exit /b %errorlevel%
