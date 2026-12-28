@echo off
setlocal
fltmc >nul 2>&1
if not errorlevel 1 goto :elevated
powershell -NoProfile -ExecutionPolicy Bypass -Command "try { Start-Process -FilePath '%~f0' -Verb RunAs -ErrorAction Stop } catch { Write-Host $_.Exception.Message; exit 1 }"
if errorlevel 1 pause
exit /b

:elevated
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-OpenVAC.ps1" -Name All -Uninstall -RemoveTrust -NoPause
echo.
pause
