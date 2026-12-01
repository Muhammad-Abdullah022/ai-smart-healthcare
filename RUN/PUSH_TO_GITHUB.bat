@echo off
title Push to GitHub
REM Uploads the project to https://github.com/Muhammad-Abdullah022/ai-smart-healthcare
REM A GitHub login window opens the first time - sign in there.
cd /d "%~dp0.."
git push -u origin main
echo.
if errorlevel 1 (echo Push failed - read the message above.) else (echo Done! Open https://github.com/Muhammad-Abdullah022/ai-smart-healthcare)
pause
