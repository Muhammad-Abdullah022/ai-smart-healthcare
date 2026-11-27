@echo off
title AI Smart Healthcare - CHECK CODE
REM Checks the Flutter code for errors and saves the result in _to_delete\analyze.txt (Claude reads it).
cd /d "%~dp0..\frontend"
echo Checking the app code... please wait (1-2 minutes)
call flutter pub get > "%~dp0..\_to_delete\analyze.txt" 2>&1
call flutter analyze --no-fatal-infos --no-fatal-warnings >> "%~dp0..\_to_delete\analyze.txt" 2>&1
echo DONE >> "%~dp0..\_to_delete\analyze.txt"
echo.
echo Done. Tell Claude: "check ho gaya"
pause
