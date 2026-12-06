import AppKit
import SwiftUI
import Combine

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class NotchController {
    let state: NotchState
    let media: MediaStore
    private let panel: NotchPanel
    private var geometry: NotchGeometry
    private var timer: Timer?
    private var screenObserver: NSObjectProtocol?
    private var lastInside = Date.distantPast
    private var from: CGRect = .zero
    private var to: CGRect = .zero
    private var started = Date.distantPast
    private var previousMode: NotchMode = .idle
    private var desktopBlocked = false
    private var lockScreen: LockScreenCoordinator?

    init(state: NotchState, media: MediaStore, screen: NSScreen) {
        self.state = state; self.media = media
        geometry = NotchGeometry(screen: screen)
        let initial = geometry.frame(width: geometry.width, height: geometry.height)
        panel = NotchPanel(contentRect: initial,
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        state.notchWidth = geometry.width
        state.notchHeight = geometry.height
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: NotchView(state: state, media: media))
        panel.setFrame(initial, display: true)
        panel.ignoresMouseEvents = true
        panel.orderFrontRegardless()
        from = initial; to = initial
        let t = Timer(timeInterval: 1.0/30, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.updateScreen() }
        lockScreen = LockScreenCoordinator(state: state, media: media) { [weak self] blocked in
            self?.setDesktopBlocked(blocked)
        }
    }
    deinit {
        timer?.invalidate()
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }
    private func updateScreen() {
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return }
        geometry = NotchGeometry(screen: screen)
        state.notchWidth = geometry.width; state.notchHeight = geometry.height
        let f = target(for: state.mode)
        from = f; to = f
        panel.setFrame(f, display: true)
    }
    func showSettings() {
        state.tab = .settings
        state.pinned = true
        lastInside = Date()
        tick()
    }
    private func target(for mode: NotchMode) -> CGRect {
        switch mode {
        case .idle: return geometry.frame(width: geometry.width, height: geometry.height)
        case .active: return geometry.frame(width: geometry.width + (state.countdown.isActive ? max(144, state.activeExtra) : state.activeExtra), height: geometry.height)
        case .expanded: return geometry.frame(width: state.expandedWidth, height: state.expandedHeight)
        }
    }
    private func contains(_ point: CGPoint, in frame: CGRect) -> Bool {
        guard frame.insetBy(dx: 0, dy: -2).contains(point) else { return false }
        let local = CGPoint(x: point.x-frame.minX, y: max(0, frame.maxY-point.y))
        return NotchShape().path(in: CGRect(origin: .zero, size: frame.size)).contains(local)
    }
    private func setDesktopBlocked(_ blocked: Bool) {
        guard desktopBlocked != blocked else { return }
        desktopBlocked = blocked
        state.pinned = false
        lastInside = .distantPast
        state.mode = .idle
        previousMode = .idle
        let frame = target(for: .idle)
        from = frame; to = frame; started = .distantPast
        panel.ignoresMouseEvents = true
        if blocked {
            panel.orderOut(nil)
        } else {
            panel.setFrame(frame, display: true)
            panel.orderFrontRegardless()
        }
    }

    private func tick() {
        guard !desktopBlocked else { return }
        let now = Date(), mouse = NSEvent.mouseLocation
        let inside = contains(mouse, in: panel.frame)
        if inside { lastInside = now }
        let hover = inside || (previousMode == .expanded && now.timeIntervalSince(lastInside) < state.collapseDelay)
        let mode: NotchMode = state.pinned || hover ? .expanded : ((media.track?.playing == true || state.countdown.isActive) ? .active : .idle)
        let desired = target(for: mode)
        if desired != to {
            from = panel.frame; to = desired; started = now
        }
        let progress = CGFloat(now.timeIntervalSince(started) / max(0.1, state.duration))
        let f = eased(progress)
        let next = CGRect(x: from.minX + (to.minX-from.minX)*f,
            y: from.minY + (to.minY-from.minY)*f,
            width: from.width + (to.width-from.width)*f,
            height: from.height + (to.height-from.height)*f)
        if next != panel.frame { panel.setFrame(next, display: true) }
        // Keep contents out of the physical camera. Reveal expanded content near the end of opening.
        if mode != previousMode || (mode == .expanded && progress >= 0.72) {
            previousMode = mode
            let visible: NotchMode = mode == .expanded && progress < 0.72
                ? ((media.track?.playing == true || state.countdown.isActive) ? .active : .idle) : mode
            if state.mode != visible { state.mode = visible }
        } else if mode != .expanded && state.mode != mode { state.mode = mode }
        panel.ignoresMouseEvents = !contains(mouse, in: panel.frame)
    }
}
