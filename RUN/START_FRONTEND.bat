@echo off
title AI Smart Healthcare - FRONTEND
REM Start START_BACKEND.bat first. Then run this and choose a device by number (Chrome, Windows, phone, emulator).
cd /d "%~dp0..\frontend"

REM If a phone or emulator is connected by USB, link it to the backend on this PC (ignored otherwise).
set ADB=adb
where adb >nul 2>&1 || set ADB="%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
%ADB% reverse tcp:8000 tcp:8000 >nul 2>&1

call flutter pub get
echo.
echo Choose where to run the app (type the number and press Enter):
REM Build this PC's Wi-Fi address into the phone app, so it also works without the USB cable.
set LANIP=
for /f "usebackq delims=" %%i in (`powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0lan_ip.ps1"`) do set LANIP=%%i
set DEFINES=
if defined LANIP (
  echo Phone app will use the backend at http://%LANIP%:8000 ^(and localhost over USB^)
  set DEFINES=--dart-define=LAN_SERVER=http://%LANIP%:8000
)
echo.
echo   1 = Chrome  ^(opens http://localhost:5000 - stable, no "web debug service" error^)
echo   2 = Phone / emulator / Windows ^(choose the device in the next list^)
echo   3 = Chrome FAST ^(release build: loads in seconds, for testing/demo; no hot reload^)
echo   ^(no key pressed in 10 seconds = 3^)
choice /c 123 /t 10 /d 3 /n /m "Press 1, 2 or 3: "
set CHOICE=%ERRORLEVEL%
if "%CHOICE%"=="2" (
  call flutter run %DEFINES%
) else (
  echo.
  echo Starting the web app... Chrome opens by itself when it is ready ^(first time takes 1-2 minutes^).
  echo Keep this window open. Press r here to reload after code changes, q to stop.
  start "" /b powershell -NoProfile -Command "for($i=0;$i -lt 240;$i++){try{Invoke-WebRequest -UseBasicParsing http://localhost:5000 -TimeoutSec 2 | Out-Null; Start-Process 'http://localhost:5000'; break}catch{Start-Sleep 2}}"
  if "%CHOICE%"=="3" (
    call flutter run -d web-server --release --web-hostname localhost --web-port 5000 %DEFINES%
  ) else (
    call flutter run -d web-server --web-hostname localhost --web-port 5000 %DEFINES%
  )
)
pause
