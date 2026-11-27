@echo off
title AI Smart Healthcare - TEST WEB (port 5000)
REM For testing: serves the app at http://localhost:5000 so Claude can click through every screen.
REM Start START_BACKEND.bat first. Keep this window open while testing.
cd /d "%~dp0..\frontend"
call flutter pub get
call flutter run -d web-server --web-port 5000 --web-hostname localhost
pause
