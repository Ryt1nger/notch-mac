import AppKit
import Combine
import Foundation
import UserNotifications

/// Pure countdown state. A deadline avoids accumulating timer callback drift.
struct Countdown: Equatable {
    enum Phase: Equatable { case ready, running, paused, finished }
    private(set) var phase: Phase = .ready
    private(set) var total: Int = 300
    private(set) var remaining: TimeInterval = 300
    private(set) var deadline: Date?
    var seconds: Int { max(0, Int(ceil(remaining))) }
    var fraction: Double { min(1, max(0, remaining / Double(total))) }
    var isActive: Bool { phase != .ready }

    mutating func configure(_ seconds: Int) {
        guard phase == .ready || phase == .finished else { return }
        total = min(359999, max(1, seconds))
        reset()
    }
    mutating func start(at now: Date) {
        guard phase != .running else { return }
        if phase != .paused { remaining = Double(total) }
        deadline = now.addingTimeInterval(remaining)
        phase = .running
    }
    mutating func update(at now: Date) {
        guard phase == .running, let deadline else { return }
        remaining = max(0, deadline.timeIntervalSince(now))
        if remaining <= 0 { phase = .finished; self.deadline = nil }
    }
    mutating func pause(at now: Date) {
        update(at: now)
        guard phase == .running else { return }
        deadline = nil
        phase = .paused
    }
    mutating func reset() {
        deadline = nil
        remaining = Double(total)
        phase = .ready
    }
    static func format(_ seconds: Int) -> String {
        let n = max(0, seconds)
        if n >= 3600 { return String(format: "%d:%02d:%02d", n / 3600, (n / 60) % 60, n % 60) }
        return String(format: "%02d:%02d", n / 60, n % 60)
    }
}

final class CountdownStore: ObservableObject {
    @Published private(set) var value = Countdown()
    @Published private(set) var notificationsEnabled = UserDefaults.standard.bool(forKey: "timerNotifications")
    private var ticker: Timer?
    var isActive: Bool { value.isActive }
    var text: String { Countdown.format(value.seconds) }
    init() {
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }
    deinit { ticker?.invalidate() }
    func configure(_ seconds: Int) { value.configure(seconds) }
    func start() { value.start(at: Date()) }
    func pause() {
        let wasRunning = value.phase == .running
        value.pause(at: Date())
        if wasRunning && value.phase == .finished { alertCompletion() }
    }
    func reset() { value.reset() }
    private func tick() {
        guard value.phase == .running else { return }
        var next = value
        next.update(at: Date())
        let finished = next.phase == .finished
        if next != value { value = next }
        if finished { alertCompletion() }
    }
    func toggleNotifications() {
        if notificationsEnabled {
            notificationsEnabled = false
            UserDefaults.standard.set(false, forKey: "timerNotifications")
            return
        }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { [weak self] granted, _ in
            DispatchQueue.main.async {
                self?.notificationsEnabled = granted
                UserDefaults.standard.set(granted, forKey: "timerNotifications")
            }
        }
    }
    private func alertCompletion() {
        NSSound.beep()
        guard notificationsEnabled else { return }
        let content = UNMutableNotificationContent()
        content.title = "Таймер"
        content.body = "Время вышло"
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
}
