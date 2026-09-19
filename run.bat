@echo off
cd /d "%~dp0"
python -c "import PIL" 2>nul || python -m pip install -r requirements.txt
if errorlevel 1 (
  echo Pillow installation failed.
  pause
  exit /b 1
)
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0TextExporter.ps1"
