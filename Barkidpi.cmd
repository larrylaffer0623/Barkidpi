@echo off
if not exist "%~dp0Barkidpi.ps1" (
  echo Barkidpi.ps1 bulunamadi.
  echo ZIP dosyasinin icinden calistirma: once "Tumunu ayikla" ile bir klasore cikar,
  echo sonra o klasordeki Barkidpi.cmd dosyasini ac.
  pause
  exit /b 1
)
if "%~1"=="" (
  start "" powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0Barkidpi.ps1"
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Barkidpi.ps1" %*
)
