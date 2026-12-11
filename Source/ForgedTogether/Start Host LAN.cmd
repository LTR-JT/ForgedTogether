@echo off
setlocal
cd /d "%~dp0"
where node.exe >nul 2>&1
if errorlevel 1 (
  echo Install Node.js 22 LTS or newer to host Forged Together.
  pause
  exit /b 1
)
echo Forged Together private-LAN alpha. Keep this relay window open while hosting.
echo Guests do not need Node.js. No router or firewall settings are changed.
node.exe Server\server.js --listen 0.0.0.0 --port 38766
pause
