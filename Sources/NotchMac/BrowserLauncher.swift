import AppKit
import CoreGraphics

final class BrowserLauncher {
    static let shared = BrowserLauncher()
    static let bundleID = "com.ryt1nger.notchmac.browser"
    private var locked = false
    private var observers: [NSObjectProtocol] = []

    private init() {
        let center = DistributedNotificationCenter.default()
        observers.append(center.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.locked = true
            for running in NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID) {
                running.hide()
            }
        })
        observers.append(center.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            self?.locked = false
        })
    }

    func open() {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        guard !locked, session?["CGSSessionScreenIsLocked"] as? Bool != true,
              session?["kCGSSessionOnConsoleKey"] as? Bool != false else { return }
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/Notch Browser.app")
        guard Bundle(url: url)?.bundleIdentifier == Self.bundleID else {
            let alert = NSAlert()
            alert.messageText = "Браузер ещё не установлен"
            alert.informativeText = "Нужна полная сборка Notch с модулем Chromium."
            alert.runModal()
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.createsNewApplicationInstance = true
        config.arguments = ["--notch-parent=\(ProcessInfo.processInfo.processIdentifier)"]
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
            guard let error else { return }
            DispatchQueue.main.async {
                let alert = NSAlert(error: error)
                alert.runModal()
            }
        }
    }
}
