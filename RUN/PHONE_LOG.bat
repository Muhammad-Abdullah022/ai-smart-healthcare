@echo off
title Phone log for Claude
REM Connect the phone by USB (USB debugging ON), open the app, then run this. Saves the log for Claude.
set ADB=adb
where adb >nul 2>&1 || set ADB="%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
%ADB% logcat -c
echo Now open the app on the phone and wait 30 seconds...
timeout /t 30 >nul
%ADB% logcat -d -t 3000 > "%~dp0..\_to_delete\phone_log.txt"
echo Done. Tell Claude: "log ready"
pause
