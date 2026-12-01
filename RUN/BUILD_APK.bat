@echo off
title AI Smart Healthcare - BUILD APK
REM Builds the Android app (APK) that talks to the online backend.
REM The online address is kept in RUN\cloud_server.txt (asked the first time).
setlocal
cd /d "%~dp0.."

set URL=
if exist "RUN\cloud_server.txt" set /p URL=<"RUN\cloud_server.txt"
if "%URL%"=="" (
  echo Paste your Render address, e.g. https://ai-smart-healthcare-api.onrender.com
  set /p URL=Online backend address: 
)
if "%URL%"=="" (
  echo No address given. Stopping.
  pause
  exit /b 1
)
REM Remove a trailing slash
if "%URL:~-1%"=="/" set URL=%URL:~0,-1%
> "RUN\cloud_server.txt" echo %URL%

echo.
echo Checking the online backend at %URL% ... (the first call can take up to a minute while it wakes up)
powershell -NoProfile -Command "try { $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 90 '%URL%/health'; Write-Host 'Backend is online:' $r.Content } catch { Write-Host 'WARNING: backend did not answer. The APK will still be built.' }"

cd frontend
echo.
echo Building the APK... this takes 3-8 minutes the first time.
call flutter pub get
call flutter build apk --release --dart-define=API_BASE_URL=%URL%
if errorlevel 1 (
  echo.
  echo BUILD FAILED - read the red message above, or tell Claude "apk build failed".
  pause
  exit /b 1
)
copy /Y "build\app\outputs\flutter-apk\app-release.apk" "%~dp0..\AI_Smart_Healthcare.apk" >nul
echo.
echo ============================================================
echo  DONE!  APK:  %~dp0..\AI_Smart_Healthcare.apk
echo  Copy it to the phone (WhatsApp / USB / Google Drive) and open it.
echo  Android will ask to allow "Install unknown apps" - allow it.
echo ============================================================
REM If a phone is connected by USB with USB debugging on, install it directly.
set ADB=adb
where adb >nul 2>&1 || set ADB="%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
%ADB% get-state >nul 2>&1 && (echo Installing on the connected phone... & %ADB% install -r "%~dp0..\AI_Smart_Healthcare.apk")
pause
