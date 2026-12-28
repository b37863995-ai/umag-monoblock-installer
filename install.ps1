[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$Repo = 'b37863995-ai/umag-monoblock-installer'
$RawBase = 'https://raw.githubusercontent.com/' + $Repo + '/main'
$ApiBase = 'https://api.github.com/repos/' + $Repo
$BaseDir = Join-Path $env:ProgramData 'UMagMonoblockSetup'
$DownloadDir = Join-Path $BaseDir 'Downloads'
$LogDir = Join-Path $BaseDir 'Logs'
$BackupDir = Join-Path $BaseDir 'Backups'
$CashDir = 'C:\umag-javafx-client-3.3.4'
$Desktop = [Environment]::GetFolderPath('Desktop')
$Startup = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup'
$LogFile = Join-Path $LogDir ('MONOBLOCK_SETUP_' + (Get-Date -Format 'yyyyMMdd_HHmmss') + '.log')
$ReportFile = Join-Path $Desktop 'Otchet_o_nastroike_monobloka.txt'
$Headers = @{ 'User-Agent' = 'UMag-Monoblock-Installer/2.0'; 'Accept' = 'application/vnd.github+json' }

foreach ($dir in @($BaseDir, $DownloadDir, $LogDir, $BackupDir)) {
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
}

function Write-Log {
    param([string]$Message)
    $line = '[' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '] ' + $Message
    Write-Host $line
    Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
}

function Test-Administrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Stop-Setup {
    param([string]$Message, [int]$Code = 1)
    Write-Log ('ERROR: ' + $Message)
    Write-Host ''
    Write-Host 'Установка остановлена. Система не будет изменяться, пока обязательные файлы не проверены.' -ForegroundColor Yellow
    exit $Code
}

try {
    Write-Log 'UMag MONOBLOCK SETUP 2.0 started.'

    if (-not (Test-Administrator)) {
        Stop-Setup -Message 'Запустите INSTALL.bat от имени администратора.' -Code 2
    }

    $os = Get-CimInstance -ClassName Win32_OperatingSystem
    if ($os.Caption -notmatch 'Windows 10|Windows 11') {
        $message = 'Поддерживаются Windows 10/11. Обнаружено: ' + $os.Caption
        Stop-Setup -Message $message -Code 3
    }

    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    $network = Test-NetConnection -ComputerName 'github.com' -Port 443 -WarningAction SilentlyContinue
    if (-not $network.TcpTestSucceeded) {
        Stop-Setup -Message 'Нет доступа к GitHub по HTTPS. Проверьте подключение Wi-Fi и повторите запуск.' -Code 4
    }

    Write-Log 'Downloading assets manifest from GitHub.'
    $manifestUrl = $RawBase + '/assets.json'
    $manifest = Invoke-RestMethod -Uri $manifestUrl -Headers $Headers

    if ($manifest.status -ne 'ready') {
        Write-Log 'The release manifest is still marked as pending.'
        Write-Host ''
        Write-Host 'РЕЛИЗ ЕЩЁ НЕ ГОТОВ К УСТАНОВКЕ.' -ForegroundColor Yellow
        Write-Host 'В GitHub пока не добавлены проверенные установочные файлы и SHA-256.'
        Write-Host 'Откройте RELEASE_ASSETS.txt в репозитории, чтобы увидеть список.'
        Stop-Setup -Message 'Нельзя продолжить: assets.json имеет статус pending.' -Code 5
    }

    $required = @($manifest.files | Where-Object { $_.required -eq $true })
    if ($required.Count -eq 0) {
        Stop-Setup -Message 'В assets.json не указаны обязательные файлы.' -Code 6
    }

    Write-Log 'Reading latest published GitHub Release.'
    $release = Invoke-RestMethod -Uri ($ApiBase + '/releases/latest') -Headers $Headers

    $downloaded = @{}
    $allItems = @($manifest.files)

    foreach ($item in $allItems) {
        $hash = [string]$item.sha256
        if ($hash -notmatch '^[A-Fa-f0-9]{64}$') {
            if ($item.required -eq $true) {
                $message = 'Для обязательного файла ' + $item.fileName + ' не задан корректный SHA-256.'
                Stop-Setup -Message $message -Code 7
            }
            Write-Log ('Optional asset skipped: no valid SHA-256 for ' + $item.fileName)
            continue
        }

        $asset = $release.assets | Where-Object { $_.name -eq $item.fileName } | Select-Object -First 1
        if (-not $asset) {
            if ($item.required -eq $true) {
                $message = 'В последнем GitHub Release отсутствует обязательный файл: ' + $item.fileName
                Stop-Setup -Message $message -Code 8
            }
            Write-Log ('Optional asset not present in release: ' + $item.fileName)
            continue
        }

        $destination = Join-Path $DownloadDir $item.fileName
        if (Test-Path -LiteralPath $destination) {
            Remove-Item -LiteralPath $destination -Force
        }

        Write-Log ('Downloading ' + $item.fileName)
        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $destination -Headers $Headers -UseBasicParsing

        if (-not (Test-Path -LiteralPath $destination)) {
            $message = 'Не удалось скачать ' + $item.fileName
            Stop-Setup -Message $message -Code 9
        }

        $actualHash = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash
        if ($actualHash -ne $hash.ToUpperInvariant()) {
            Remove-Item -LiteralPath $destination -Force
            $message = 'SHA-256 не совпал для ' + $item.fileName + '. Файл удалён.'
            Stop-Setup -Message $message -Code 10
        }

        $downloaded[$item.id] = $destination
        Write-Log ('Verified SHA-256: ' + $item.fileName)
    }

    foreach ($item in $required) {
        if (-not $downloaded.ContainsKey([string]$item.id)) {
            $message = 'Не загружен обязательный компонент: ' + $item.fileName
            Stop-Setup -Message $message -Code 11
        }
    }

    Write-Log 'All required downloads verified. Starting Windows configuration.'

    # Keep the Kazakhstan time-zone setting from the original setup script.
    tzutil.exe /s 'West Asia Standard Time' | Out-Null
    Set-Service -Name W32Time -StartupType Automatic
    Start-Service -Name W32Time
    & w32tm.exe /resync | Out-Null

    # Keep the display and computer awake, matching the original monoblock setup.
    & powercfg.exe /change monitor-timeout-ac 0
    & powercfg.exe /change monitor-timeout-dc 0
    & powercfg.exe /change standby-timeout-ac 0
    & powercfg.exe /change standby-timeout-dc 0

    # Touch keyboard and taskbar feed preferences.
    New-Item -Path 'HKCU:\Software\Microsoft\TabletTip\1.7' -Force | Out-Null
    New-ItemProperty -Path 'HKCU:\Software\Microsoft\TabletTip\1.7' -Name 'TipbandDesiredVisibility' -PropertyType DWord -Value 1 -Force | Out-Null
    New-Item -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Feeds' -Force | Out-Null
    New-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Feeds' -Name 'ShellFeedsTaskbarViewMode' -PropertyType DWord -Value 2 -Force | Out-Null

    # Do not disable Windows Update and do not embed Wi-Fi passwords.
    Write-Log 'Windows Update policy left unchanged. Existing Wi-Fi connection is used; no Wi-Fi credentials are stored.'

    # Stage the UMag folder before replacing anything.
    $extractDir = Join-Path $BaseDir 'UMAG_EXTRACT'
    $stageDir = Join-Path $BaseDir 'UMAG_STAGE'
    if (Test-Path $extractDir) { Remove-Item $extractDir -Recurse -Force }
    if (Test-Path $stageDir) { Remove-Item $stageDir -Recurse -Force }
    New-Item -ItemType Directory -Path $extractDir -Force | Out-Null
    Expand-Archive -LiteralPath $downloaded['umag_client'] -DestinationPath $extractDir -Force

    $clientBat = Get-ChildItem -LiteralPath $extractDir -Filter 'client.bat' -Recurse -File | Select-Object -First 1
    if (-not $clientBat) {
        Stop-Setup -Message 'В архиве UMag не найден client.bat. Старая версия не затронута.' -Code 12
    }

    New-Item -ItemType Directory -Path $stageDir -Force | Out-Null
    Copy-Item -Path (Join-Path $clientBat.DirectoryName '*') -Destination $stageDir -Recurse -Force
    if (-not (Test-Path (Join-Path $stageDir 'client.bat'))) {
        Stop-Setup -Message 'Не удалось подготовить новую папку UMag. Старая версия не затронута.' -Code 13
    }

    $backupPath = $null
    if (Test-Path $CashDir) {
        $backupPath = Join-Path $BackupDir ('umag-javafx-client-3.3.4_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
        Write-Log ('Backing up current UMag folder to ' + $backupPath)
        Move-Item -LiteralPath $CashDir -Destination $backupPath
    }

    try {
        Move-Item -LiteralPath $stageDir -Destination $CashDir
    }
    catch {
        if ($backupPath -and (Test-Path $backupPath) -and -not (Test-Path $CashDir)) {
            Move-Item -LiteralPath $backupPath -Destination $CashDir
        }
        throw
    }

    if ($downloaded.ContainsKey('umag_icon')) {
        Copy-Item -LiteralPath $downloaded['umag_icon'] -Destination (Join-Path $CashDir 'umag.ico') -Force
    }

    # Copy utility files and printer driver packages to the Desktop, as in the original script.
    $copyMap = @{
        anydesk = 'AnyDesk.exe'
        supremo = 'Supremo.exe'
        yandex = 'Yandex.exe'
        xprinter_v777 = 'XPrinter_Driver_Setup_V7.77.zip'
        xprinter_2024 = 'XPrinter_2024.2.zip'
        temp_delete = 'temp-delete.bat'
    }

    foreach ($id in $copyMap.Keys) {
        if ($downloaded.ContainsKey($id)) {
            Copy-Item -LiteralPath $downloaded[$id] -Destination (Join-Path $Desktop $copyMap[$id]) -Force
            Write-Log ('Copied to Desktop: ' + $copyMap[$id])
        }
    }

    # Create Desktop and Startup shortcuts only after client.bat has been validated.
    $clientPath = Join-Path $CashDir 'client.bat'
    $shell = New-Object -ComObject WScript.Shell

    $desktopShortcut = $shell.CreateShortcut((Join-Path $Desktop 'UMag.lnk'))
    $desktopShortcut.TargetPath = $env:ComSpec
    $desktopShortcut.Arguments = '/c "' + $clientPath + '"'
    $desktopShortcut.WorkingDirectory = $CashDir
    if (Test-Path (Join-Path $CashDir 'umag.ico')) {
        $desktopShortcut.IconLocation = Join-Path $CashDir 'umag.ico'
    }
    $desktopShortcut.Save()

    New-Item -ItemType Directory -Path $Startup -Force | Out-Null
    $startupShortcut = $shell.CreateShortcut((Join-Path $Startup 'UMag.lnk'))
    $startupShortcut.TargetPath = $env:ComSpec
    $startupShortcut.Arguments = '/c "' + $clientPath + '"'
    $startupShortcut.WorkingDirectory = $CashDir
    if (Test-Path (Join-Path $CashDir 'umag.ico')) {
        $startupShortcut.IconLocation = Join-Path $CashDir 'umag.ico'
    }
    $startupShortcut.Save()

    # Run GUI installers one by one, keeping the original confirmation behavior.
    foreach ($id in @('winrar', 'java', 'yandex')) {
        if ($downloaded.ContainsKey($id)) {
            $answer = Read-Host ('Запустить установщик ' + $id + ' сейчас? (Y/N)')
            if ($answer -match '^(Y|Д|ДА)$') {
                Write-Log ('Starting installer: ' + $id)
                Start-Process -FilePath $downloaded[$id] -Wait
                Write-Log ('Installer closed: ' + $id)
            }
            else {
                Write-Log ('Installer skipped by user: ' + $id)
            }
        }
    }

    @(
        'ОТЧЁТ О НАСТРОЙКЕ МОНОБЛОКА'
        ('Дата: ' + (Get-Date -Format 'dd.MM.yyyy HH:mm:ss'))
        ''
        'Выполнено:'
        '- Настроен часовой пояс West Asia Standard Time (UTC+05:00).'
        '- Включена служба синхронизации времени Windows.'
        '- Отключены тайм-ауты экрана и сна.'
        '- Подготовлена папка UMag и создана резервная копия прежней версии (если она была).'
        '- Созданы ярлык UMag на рабочем столе и ярлык в автозагрузке.'
        '- Утилиты и драйверы скопированы на рабочий стол, если они присутствовали в релизе.'
        ''
        'Не изменялось:'
        '- Политика Windows Update.'
        '- Параметры и пароль Wi-Fi.'
        ''
        ('Журнал: ' + $LogFile)
        ('Резервная копия: ' + $(if ($backupPath) { $backupPath } else { 'Не требовалась' }))
        ''
        'Вручную проверьте: масштаб экрана 100%, установку драйвера принтера, печать, покупательский дисплей и запуск UMag.'
    ) | Set-Content -LiteralPath $ReportFile -Encoding UTF8

    Write-Log 'Setup tasks completed. Verify UMag, printer and customer display before using the register.'
    Write-Host ''
    Write-Host 'ГОТОВО. Перед эксплуатацией проверьте кассу, печать и покупательский дисплей.' -ForegroundColor Green
    Write-Host ('Отчёт: ' + $ReportFile)
    Write-Host ('Журнал: ' + $LogFile)
    exit 0
}
catch {
    try { Write-Log ('FATAL: ' + $_.Exception.Message) } catch {}
    Write-Host ''
    Write-Host ('КРИТИЧЕСКАЯ ОШИБКА: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host ('Журнал: ' + $LogFile)
    exit 1
}
