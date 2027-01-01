@echo off
REM INFINITY analysis server - Windows
REM Needs Python 3.10 or newer from https://www.python.org/downloads/windows/
REM Tick "Add python.exe to PATH" in the installer.

where python >nul 2>nul
if errorlevel 1 (
  echo Python is not installed or not on PATH.
  echo Install Python 3.10 or newer from https://www.python.org/downloads/windows/
  echo and tick "Add python.exe to PATH", then run this file again.
  pause
  exit /b 1
)

if not exist .venv (
  echo Creating the Python environment, this happens once...
  python -m venv .venv
)
call .venv\Scripts\activate
python -m pip install --quiet --upgrade pip
python -m pip install --quiet -r requirements.txt
echo.
echo Starting. Leave this window open while the phone app is in use.
echo Close it to stop the server.
python main.py
pause
