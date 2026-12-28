@echo off
setlocal EnableExtensions
chcp 65001 >nul
title UMag MONOBLOCK SETUP 2.0

set "REPO_RAW=https://raw.githubusercontent.com/b37863995-ai/umag-monoblock-installer/main"
set "WORK=%ProgramData%\UMagMonoblockSetup\bootstrap"

echo ============================================================
echo                 UMag MONOBLOCK SETUP 2.0
echo ============================================================
echo.
echo This launcher downloads the installer from GitHub.
echo No USB drive or preloaded setup files are required.
echo.

net session >nul 2>&1
if errorlevel 1 (
    echo Administrator permission is required.
    powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

if not exist "%WORK%" mkdir "%WORK%" >nul 2>&1

echo [1/2] Downloading the current PowerShell installer...
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
 "$ErrorActionPreference='Stop'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; Invoke-WebRequest -UseBasicParsing -Uri '%REPO_RAW%/install.ps1' -OutFile '%WORK%\install.ps1'; if (!(Test-Path '%WORK%\install.ps1')) { throw 'Installer download failed.' }"
if errorlevel 1 (
    echo ERROR: Could not download install.ps1 from GitHub.
    pause
    exit /b 10
)

echo.
echo [2/2] Starting the installer...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%WORK%\install.ps1"
set "RC=%ERRORLEVEL%"

echo.
if not "%RC%"=="0" (
    echo Setup stopped with error code %RC%.
    echo Check the log in %%ProgramData%%\UMagMonoblockSetup\Logs
) else (
    echo Setup finished. Check the installation report.
)
pause
exit /b %RC%
