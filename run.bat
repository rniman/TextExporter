@echo off
cd /d "%~dp0"
start "" powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0launcher.ps1"
if errorlevel 1 (
  echo Unable to start Windows PowerShell.
  pause
  exit /b 1
)
