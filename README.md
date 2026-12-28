# UMag Monoblock Installer

Онлайн-подготовка Windows 10/11 для кассового рабочего места UMag. На моноблоке нужен только скачанный `INSTALL.bat`; установочные пакеты размещаются в GitHub Releases.

## Текущий статус

**Не готов к эксплуатации.** `assets.json` пока имеет статус `pending`, а исполняемые установщики и их SHA-256 ещё не добавлены. При таком статусе скрипт безопасно останавливается до изменения системных настроек.

## Как запустить после выпуска проверенного релиза

1. На моноблоке подключитесь к рабочему Wi-Fi.
2. Скачайте [INSTALL.bat](https://raw.githubusercontent.com/b37863995-ai/umag-monoblock-installer/main/INSTALL.bat) на рабочий стол.
3. Нажмите правой кнопкой мыши → «Запуск от имени администратора».
4. Загрузчик скачает актуальный `install.ps1` из этого репозитория.
5. PowerShell-установщик скачает файлы из последнего опубликованного GitHub Release и сверит SHA-256.

USB-флешка и заранее сохранённые установочные файлы не требуются. Один загрузчик `INSTALL.bat` скачивается с GitHub на каждый моноблок.

## Что делает установщик

- Проверяет права администратора, Windows 10/11 и доступность GitHub по HTTPS.
- Загружает только файлы, перечисленные в `assets.json` и опубликованные в последнем Release.
- Проверяет SHA-256 каждого файла до начала установки.
- Распаковывает UMag 3.3.4 во временную папку, проверяет наличие `client.bat` и только после этого заменяет рабочую папку.
- Сохраняет прежнюю папку UMag в `C:\ProgramData\UMagMonoblockSetup\Backups`.
- Настраивает часовой пояс, синхронизацию времени и параметры сна/экрана.
- Создаёт ярлык UMag на рабочем столе и в автозагрузке.
- Копирует дополнительные программы и драйверы на рабочий стол, если они включены в Release.
- Запускает установщики WinRAR, Java и Яндекс Браузера по отдельному подтверждению.

## Важные ограничения

- Windows Update не отключается.
- Пароль Wi-Fi и другие секреты не хранятся в публичном репозитории.
- Драйверы XPrinter на текущем этапе копируются на рабочий стол; автоматически они не устанавливаются, как и в исходном BAT.
- Настройка принтера и покупательского дисплея остаётся ручной.
- Перед использованием на рабочей кассе необходим тест на отдельном моноблоке.

## Подготовка первого Release

См. `RELEASE_ASSETS.txt`. Загружайте только официальные дистрибутивы, распространение которых разрешено. Для каждого бинарного файла укажите точное имя и SHA-256 в `assets.json`, затем установите `status` в `ready`.

Пока проверенные дистрибутивы не опубликованы, **не запускайте установщик на рабочей кассе**.
## Troubleshooting: PowerShell parser errors

If PowerShell reports `Missing closing '}'`, `Try statement is missing its Catch`, or mojibake such as `Рџ...`, you may be running an older downloaded copy or a UTF-8 script without a BOM under Windows PowerShell 5.1.

Download the latest `INSTALL.bat` again from the raw link above. The current bootstrap adds a UTF-8 BOM to the downloaded PowerShell script when required and validates its syntax before starting it. Do not rerun an old copy from `C:\ProgramData\MonoblockSetup`.
