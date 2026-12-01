@echo off
title Save all changes and upload to GitHub
REM Saves (commits) every change and uploads it to GitHub. Render then updates the online backend by itself.
REM Secret files (.env, Doctor_Logins.xlsx...) are skipped by .gitignore.
cd /d "%~dp0.."
git add -A
git commit -m "Update app"
git push -u origin main
echo.
if errorlevel 1 (echo Upload failed - read the message above.) else (echo Done! Render will update the backend in 2-5 minutes.)
pause
