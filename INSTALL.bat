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

echo [1/3] Downloading the current PowerShell installer...
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; $p='%WORK%\install.ps1'; Invoke-WebRequest -UseBasicParsing -Uri '%REPO_RAW%/install.ps1' -OutFile $p; $b=[IO.File]::ReadAllBytes($p); if($b.Length -lt 3 -or $b[0] -ne 239 -or $b[1] -ne 187 -or $b[2] -ne 191){[IO.File]::WriteAllBytes($p,([byte[]](239,187,191)+$b))}; $t=$null; $e=$null; [System.Management.Automation.Language.Parser]::ParseFile($p,[ref]$t,[ref]$e) | Out-Null; if($e.Count -gt 0){$e | ForEach-Object {Write-Host $_.Message}; exit 20}; exit 0"
if errorlevel 1 (
    echo ERROR: Download or PowerShell syntax validation failed.
    echo Check the network connection and try again.
    pause
    exit /b 10
)

echo.
echo [2/3] The script passed PowerShell syntax validation.
echo [3/3] Starting the installer...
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