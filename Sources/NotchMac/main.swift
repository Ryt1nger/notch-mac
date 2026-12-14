import AppKit
import SwiftUI
import ServiceManagement
import Darwin

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: NotchController?
    private var statusItem: NSStatusItem?
    private var loginItem: NSMenuItem?
    private lazy var state = NotchState()
    private lazy var media = MediaStore()

    func applicationDidFinishLaunching(_ notification: Notification) {
        startupLog("didFinishLaunching")
        NSApp.setActivationPolicy(.accessory)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "Notch")
        let menu = NSMenu()
        let settings = NSMenuItem(title: "Настройки Notch", action: #selector(openSettings), keyEquivalent: "")
        settings.target = self; menu.addItem(settings)
        let unpin = NSMenuItem(title: "Свернуть панель", action: #selector(collapse), keyEquivalent: "")
        unpin.target = self; menu.addItem(unpin)
        let login = NSMenuItem(title: "Запускать при входе", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        loginItem = login
        let browser = NSMenuItem(title: "Открыть браузер Notch", action: #selector(openBrowser), keyEquivalent: "")
        browser.target = self; menu.addItem(browser)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Выйти из Notch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp; menu.addItem(quit)
        item.menu = menu
        statusItem = item
        startupLog("menu ready")
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main {
                self.controller = NotchController(state: self.state, media: self.media, screen: screen)
                startupLog("panel ready")
            } else { startupLog("no screen available") }
            if CommandLine.arguments.contains("--smoke-test") {
                guard self.controller != nil else { exit(3) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                    startupLog("smoke test passed")
                    NSApp.terminate(nil)
                }
            }
        }
    }
    @objc private func openBrowser() { BrowserLauncher.shared.open() }
    @objc private func openSettings() { controller?.showSettings() }
    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
            loginItem?.state = SMAppService.mainApp.status == .enabled ? .on : .off
            if SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Не удалось изменить автозапуск"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }
    @objc private func collapse() { state.pinned = false }
}

func startupLog(_ message: String) {
    FileHandle.standardError.write(Data(("Notch: " + message + "\n").utf8))
}

startupLog("entered main")
if CommandLine.arguments.contains("--check-launch") {
    startupLog("launch check passed")
    exit(0)
}

// Keep the advisory lock alive for this process. The kernel releases it on exit.
let lockPath = (NSTemporaryDirectory() as NSString).appendingPathComponent("com.ryt1nger.notchmac.instance.lock")
let instanceLock = open(lockPath, O_CREAT | O_RDWR | O_NOFOLLOW, S_IRUSR | S_IWUSR)
guard instanceLock >= 0 else {
    startupLog("cannot open instance lock: " + String(errno))
    exit(1)
}
guard lockf(instanceLock, F_TLOCK, 0) == 0 else {
    startupLog("another instance is running, or instance lock unavailable")
    close(instanceLock)
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
