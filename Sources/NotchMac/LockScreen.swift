import AppKit
import CoreGraphics
import Combine
import SwiftUI

struct LockScreenSettings: View {
    @AppStorage("lockScreen.enabled") private var enabled = false
    @AppStorage("lockScreen.music") private var music = false
    @AppStorage("lockScreen.timer") private var timer = true
    @AppStorage("lockScreen.battery") private var battery = true

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Divider()
            Text("Экран блокировки")
                .font(.system(size: 12, weight: .semibold))
            Toggle("Показывать Notch (экспериментально)", isOn: $enabled)
            if enabled {
                Toggle("Музыка и обложка", isOn: $music)
                Toggle("Таймер", isOn: $timer)
                Toggle("Заряд при подключённом питании", isOn: $battery)
                Text("Только статус после блокировки. Без управления, файлов или доступа к рабочему столу.")
                    .font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }.toggleStyle(.switch).controlSize(.small)
    }
}

/// A dedicated read-only panel. Never move the interactive desktop panel
/// to the login window or make it visible without login.
final class LockScreenCoordinator {
    private let state: NotchState
    private let media: MediaStore
    private let onBlocked: (Bool) -> Void
    private var panel: NotchPanel?
    private var timer: Timer?
    private var observations: [(NotificationCenter, NSObjectProtocol)] = []
    private var notifiedLocked = false
    private var displaySleeping = false
    private var lastBlocked = false
    private let model = LockPresentationModel()

    init(state: NotchState, media: MediaStore, onBlocked: @escaping (Bool) -> Void) {
        self.state = state
        self.media = media
        self.onBlocked = onBlocked

        let distributed = DistributedNotificationCenter.default()
        observe(distributed, Notification.Name("com.apple.screenIsLocked")) { [weak self] in
            self?.notifiedLocked = true
            self?.refresh()
        }
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked")) { [weak self] in
            self?.notifiedLocked = false
            self?.refresh()
        }
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.screensDidSleepNotification) { [weak self] in
            self?.displaySleeping = true
            self?.refresh()
        }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { [weak self] in
            self?.displaySleeping = false
            self?.refresh()
        }
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { [weak self] in self?.refresh() }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { [weak self] in
            if (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool != true {
                self?.notifiedLocked = false
            }
            self?.refresh()
        }
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        refresh()
    }

    deinit {
        timer?.invalidate()
        observations.forEach { $0.0.removeObserver($0.1) }
        panel?.orderOut(nil)
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, action: @escaping () -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { _ in action() }
        observations.append((center, token))
    }

    private func refresh() {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        let onConsole = session?["kCGSSessionOnConsoleKey"] as? Bool
        let loginDone = session?["kCGSSessionLoginDoneKey"] as? Bool
        // Screen lock flag is not an API guarantee. The distributed notifications
        // supplement it. Require a known logged-in console session to show anything.
        let locked = notifiedLocked || (session?["CGSSessionScreenIsLocked"] as? Bool == true)
        let blocked = locked || onConsole == false
        if blocked != lastBlocked {
            lastBlocked = blocked
            onBlocked(blocked)
        }
        let d = UserDefaults.standard
        guard LockScreenVisibility.allows(locked: locked, onConsole: onConsole, loginDone: loginDone,
                                          displaySleeping: displaySleeping, enabled: d.bool(forKey: "lockScreen.enabled")),
              let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) else {
            panel?.orderOut(nil)
            return
        }

        let showTimer = (d.object(forKey: "lockScreen.timer") as? Bool ?? true) && state.countdown.isActive
        let showMusic = d.bool(forKey: "lockScreen.music") && media.track?.playing == true
        let showBattery = (d.object(forKey: "lockScreen.battery") as? Bool ?? true) && state.charging
        guard showTimer || showMusic || showBattery else {
            panel?.orderOut(nil)
            return
        }

        let geometry = NotchGeometry(screen: screen)
        let frame = geometry.frame(width: geometry.width + max(144, state.activeExtra), height: geometry.height)
        let presentation = LockPresentation(
            cameraWidth: geometry.width,
            height: geometry.height,
            track: showMusic ? media.track : nil,
            countdown: showTimer ? state.countdown.text : nil,
            battery: showBattery ? state.battery : nil
        )
        if model.value != presentation { model.value = presentation }
        if panel == nil {
            let p = NotchPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.hidesOnDeactivate = false
            p.isReleasedWhenClosed = false
            p.ignoresMouseEvents = true
            p.canBecomeVisibleWithoutLogin = true
            // Public window-level API, but the lock-screen compositing behavior
            // is not a supported lock-screen widget API. It may be suppressed by macOS.
            p.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 1)
            p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            p.contentView = NSHostingView(rootView: LockStatusView(model: model))
            panel = p
        }
        guard let panel else { return }
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }
}

enum LockScreenVisibility {
    static func allows(locked: Bool, onConsole: Bool?, loginDone: Bool?, displaySleeping: Bool, enabled: Bool) -> Bool {
        locked && onConsole == true && loginDone == true && !displaySleeping && enabled
    }
}

struct LockPresentation: Equatable {
    var cameraWidth: CGFloat = 209
    var height: CGFloat = 38
    var track: Track?
    var countdown: String?
    var battery: Int?
}

private final class LockPresentationModel: ObservableObject {
    @Published var value = LockPresentation()
}

private struct LockStatusView: View {
    @ObservedObject var model: LockPresentationModel
    var body: some View {
        let value = model.value
        ZStack {
            NotchShape().fill(.black)
            HStack(spacing: 0) {
                Group {
                    if let track = value.track {
                        Artwork(track: track, size: max(14, value.height - 10))
                    } else if value.countdown != nil {
                        Image(systemName: "timer").foregroundStyle(Color.orange)
                    } else {
                        Image(systemName: "battery.100.bolt").foregroundStyle(Color.green)
                    }
                }.frame(maxWidth: .infinity)
                Color.clear.frame(width: value.cameraWidth)
                Group {
                    if let text = value.countdown {
                        Text(text).monospacedDigit().foregroundStyle(Color.orange)
                    } else if value.track != nil {
                        Wave(playing: true)
                    } else if let battery = value.battery {
                        Text("\(battery)%").monospacedDigit().foregroundStyle(Color.green)
                    }
                }.frame(maxWidth: .infinity)
            }
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .padding(.horizontal, 9)
        }
        .clipShape(NotchShape())
        .environment(\.colorScheme, .dark)
        .allowsHitTesting(false)
    }
}
