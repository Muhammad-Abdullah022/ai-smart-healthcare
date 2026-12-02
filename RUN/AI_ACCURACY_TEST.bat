@echo off
title AI Smart Healthcare - AI ACCURACY TEST
REM Runs 189 test patients through the real symptom checker (same code + same AI) and saves an Excel report.
REM Uses a temporary in-memory database: nothing is added to your real MongoDB. Takes about 20-40 minutes.
cd /d "%~dp0..\backend"
if not exist .venv (
  echo Run START_BACKEND.bat once first, so the Python environment is created.
  pause
  exit /b 1
)
call .venv\Scripts\activate
pip install -q -r requirements.txt
echo.
echo Testing the AI on 189 cases... keep this window open (you can use the PC meanwhile).
echo.
python eval\run_eval.py
echo.
echo Report saved in backend\eval\results. Tell Claude: "test done"
pause
