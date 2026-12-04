import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: NotchController?
    private var statusItem: NSStatusItem?
    private let state = NotchState()
    private let media = MediaStore()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main {
            controller = NotchController(state: state, media: media, screen: screen)
        }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "Notch")
        let menu = NSMenu()
        let settings = NSMenuItem(title: "Настройки Notch", action: #selector(openSettings), keyEquivalent: "")
        settings.target = self; menu.addItem(settings)
        let unpin = NSMenuItem(title: "Свернуть панель", action: #selector(collapse), keyEquivalent: "")
        unpin.target = self; menu.addItem(unpin)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Выйти из Notch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp; menu.addItem(quit)
        item.menu = menu
        statusItem = item
    }
    @objc private func openSettings() { controller?.showSettings() }
    @objc private func collapse() { state.pinned = false }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
