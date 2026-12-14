# Notch Mac · 0.1.1

Нативный Dynamic Notch для MacBook Air M2, macOS 13+. SwiftUI и AppKit, с встраиваемым MediaRemote Adapter (BSD-3-Clause). Приложение-агент: без Dock и Cmd+Tab, управление через меню в строке состояния.

## Сборка на Mac

Установить Xcode Command Line Tools (xcode-select --install) и CMake (brew install cmake), затем:

    git clone -b feature/native-notch https://github.com/Ryt1nger/notch-mac.git
    cd notch-mac
    bash scripts/build.sh
    open dist/Notch.app

Для готовой сборки скачайте Notch-macOS из Artifacts успешного запуска GitHub Actions, распакуйте ZIP, перенесите Notch.app в Applications и откройте его.

## Интерфейс

- Idle: геометрия физической камеры через NSScreen, активный режим сохраняет высоту.
- Active: расширение по ширине, мини-обложка слева, декоративный индикатор справа (не анализ звука).
- Hover: единый черный силуэт, расширение и плавное сворачивание. Навигация — SF Symbols без подложек, камера остается свободной. Pin удерживает панель открытой.
- Главная: часы, дата, батарея, компактная информация о воспроизведении и количество файлов.
- Файлы: перетащить в трей, двойной клик открыть, перетащить из трея, контекстное меню. Трей хранит локальные ссылки на оригиналы, не копирует и не удаляет их. Если оригинал перемещен, ссылку нужно обновить. AirDrop открывает Finder AirDrop.
- Настройки: ширина активного режима, ширина и высота раскрытой панели, скорость анимации, задержка сворачивания, сброс. Высота active намеренно равна физической.

## Яндекс Музыка

По умолчанию Notch читает системный Now Playing через встроенный MediaRemote Adapter, включая отдельное приложение Яндекс Музыки, если оно публикует системные метаданные. Запустите трек в приложении — браузер не нужен. При доступных командах работают пауза, предыдущий/следующий трек и перемотка. Проверка на физическом Mac обязательна: MediaRemote — закрытый API, и будущие версии macOS могут нарушить совместимость. Адаптер собирается из фиксированного коммита, лицензия включена в приложение. Другие системные плееры также поддерживаются.

Экспериментальная opt-in интеграция веб-версии Chrome/Safari через AppleScript и Media Session/HTML media elements. Открыть music.yandex.ru, запустить трек, включить интеграцию на экране музыки. В Chrome: View > Developer > Allow JavaScript from Apple Events; в Safari: Settings > Advanced > Show features for web developers, Developer Settings > Allow JavaScript from Apple Events. Разрешить автоматизацию при запросе macOS. Приложение обращается только к вкладкам music.yandex.ru/com/kz/by. Сторонние данные не отправляются, обложки загружаются по HTTPS.

Данные о треке/статусе зависят от реализации веб-плеера. Управление play/pause и перемотка только при доступном HTML audio/video. Веб-адаптер не поддерживает переключение треков. Настоящий аудио-анализ пока не реализован. Нет фейковых треков. Интеграция выключена по умолчанию.

## Проверка

swift test; bash scripts/build.sh. GitHub Actions собирает приложение на macOS и публикует ZIP. Сборка ad-hoc signed, без notarization. Проверить на физическом MacBook: точное совпадение плеч, hover, меню, файлы, музыка и отсутствие Dock. Автозапуск можно включить через меню Notch → «Запускать при входе». Для стабильного автозапуска поместите Notch.app в Applications.

## Диагностика запуска (macOS 26)

DMG содержит Notch.app и ссылку Applications. Установка: перенести приложение в Applications, извлечь образ. Сборка ad-hoc, не notarized; DMG не заменяет Developer ID. Не отключайте SIP/Gatekeeper. При обычном отказе macOS используйте штатное «Всё равно открыть» для проверенной сборки.

Если скачанная сборка зависает еще до main, можно проверить локальную сборку без Homebrew: `bash scripts/build.sh --without-media` (интерфейс без нативного адаптера), либо `bash scripts/build.sh --reuse-adapter "$HOME/Desktop/Notch.app"` при наличии старой проверенной сборки с адаптером. Оригинальная копия не изменяется. `dist/Notch.app/Contents/MacOS/NotchMac --check-launch` проверяет достижение main; `bash scripts/smoke.sh` проверяет также инициализацию GUI. Не запускайте тест одновременно с другой копией Notch. Приложение пишет этапы запуска в stderr. CI использует ARM64 macOS 26. Проверка на конкретном физическом устройстве всё равно обязательна.

## Экран блокировки и стеклянные часы

В macOS 26 цифры часов используют SwiftUI Liquid Glass по контуру глифов, без пользовательского градиента; при Reduce Transparency используется непрозрачный вариант. Режим блокировки экспериментальный и выключен по умолчанию. Включается в настройках Notch, музыкальные обложки разрешаются отдельно. Окно только отображает статус, игнорирует все события мыши и не становится key/main. Обычная панель скрывается при блокировке. Режим не запускается до первого входа в систему, не предназначен для FileVault/login screen и может не отображаться на некоторых версиях macOS. Никаких изменений системных настроек безопасности не требуется. Проверять физически через Control+Command+Q и разблокировку. Не обещать совместимость по результатам обычного CI smoke-test.

## Notch Browser (experimental)
The globe opens an optional bundled Electron 45.6.1 Chromium helper with an independent persistent profile, tabs and session restoration. It is an LSUIElement application component, not Google Chrome. The OS still sees its ordinary window and processes. It cannot be used while locked. Remote sites have sandboxed renderers and no Node or privileged preload; site permissions are denied in this MVP. Build with `NOTCH_WITH_BROWSER=1 bash scripts/build.sh` or reuse the media adapter. The browser runtime requires a large download. Update the pinned Electron release regularly for security fixes.

### Browser downloads
Chromium downloads use a native Save dialog starting in Downloads. The browser sidebar shows progress, speed, pause, resume, cancellation and persistent history; completed files can be revealed in Finder. Closing the browser window hides it while ongoing transfers continue; quitting the browser or Notch stops them. Resume depends on server support; no restart persistence of partial transfers is promised. No file auto-opening, no automatic tray import. The Chromium smoke test downloads a local fixture and verifies exact bytes.

### Local media viewer
Use Open media (or Cmd+O in browser chrome) or Open in the download sidebar. The viewer supports common image, audio and video extensions; actual playback depends on Chromium codec support. No PDF, SVG, HTML, executables or arbitrary file URLs. Each preview uses a random capability URL in a separate in-memory session with network requests denied, no preload, no Node, no site permissions. Only the selected regular file is streamed, including byte-range reads; closing a tab revokes its capability. Local tabs are not restored across app restarts. Smoke tests check actual image rendering and reject an unregistered path.

### Fullscreen video
Only the active visible tab may receive the fullscreen permission; camera, microphone, capture and other permissions remain denied. HTML fullscreen expands the current WebContentsView to the entire window, using macOS simple fullscreen when needed. Escape, closing the tab, hiding the browser or exiting fullscreen restores normal layout. The toolbar also offers a whole-window fullscreen button. Smoke tests exercise the real Fullscreen API in website and local video elements and check layout restoration (not codec decoding).
