import AppKit
import Combine
import Foundation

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
    func pause() { value.pause(at: Date()) }
    func reset() { value.reset() }
    private func tick() {
        guard value.phase == .running else { return }
        var next = value
        next.update(at: Date())
        let finished = next.phase == .finished
        if next != value { value = next }
        if finished { NSSound.beep() }
    }
}
