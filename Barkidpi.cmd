@echo off
if not exist "%~dp0Barkidpi.ps1" (
  echo Barkidpi.ps1 bulunamadi.
  echo ZIP dosyasinin icinden calistirma: once "Tumunu ayikla" ile bir klasore cikar,
  echo sonra o klasordeki Barkidpi.cmd dosyasini ac.
  pause
  exit /b 1
)
if "%~1"=="" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Barkidpi.ps1" Sina
  if errorlevel 1 (
    echo.
    echo Barkidpi acilamadi: Windows bu bilgisayarda PowerShell betiklerini kisitliyor.
    echo Okul ya da is bilgisayari ilkesi, Akilli Uygulama Denetimi ya da antivirus olabilir.
    pause
    exit /b 5
  )
  start "" powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0Barkidpi.ps1"
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Barkidpi.ps1" %*
)
