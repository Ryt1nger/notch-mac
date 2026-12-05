import AppKit
import SwiftUI
import Combine
import IOKit.ps

final class NotchState: ObservableObject {
    let countdown = CountdownStore()
    @Published var mode: NotchMode = .idle
    @Published var tab: NotchTab = .home
    @Published var notchWidth: CGFloat = 180
    @Published var notchHeight: CGFloat = 28
    @Published var activeExtra: Double { didSet { defaults.set(activeExtra, forKey: "activeExtra") } }
    @Published var expandedWidth: Double { didSet { defaults.set(expandedWidth, forKey: "expandedWidth") } }
    @Published var expandedHeight: Double { didSet { defaults.set(expandedHeight, forKey: "expandedHeight") } }
    @Published var duration: Double { didSet { defaults.set(duration, forKey: "duration") } }
    @Published var collapseDelay: Double { didSet { defaults.set(collapseDelay, forKey: "collapseDelay") } }
    @Published var files: [URL] = [] { didSet { defaults.set(files.map { $0.path }, forKey: "trayPaths") } }
    @Published var battery = 0
    @Published var charging = false
    @Published var pinned = false
    private let defaults = UserDefaults.standard
    private var batteryTimer: Timer?

    init() {
        let d = UserDefaults.standard
        func number(_ k: String, _ fallback: Double, _ range: ClosedRange<Double>) -> Double {
            guard let n = d.object(forKey: k) as? NSNumber else { return fallback }
            return min(range.upperBound, max(range.lowerBound, n.doubleValue))
        }
        activeExtra = number("activeExtra", 92, 48...200)
        expandedWidth = number("expandedWidth", 620, 480...780)
        expandedHeight = number("expandedHeight", 218, 180...380)
        duration = number("duration", 0.26, 0.1...0.6)
        collapseDelay = number("collapseDelay", 0.35, 0...1.5)
        files = (d.stringArray(forKey: "trayPaths") ?? []).map { URL(fileURLWithPath: $0) }
        updateBattery()
        batteryTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.updateBattery() }
    }

    func resetSizes() {
        activeExtra = 92; expandedWidth = 620; expandedHeight = 218; duration = 0.26; collapseDelay = 0.35
    }
    func add(_ url: URL) {
        guard url.isFileURL, FileManager.default.fileExists(atPath: url.path) else { return }
        let u = url.standardizedFileURL
        guard !files.contains(u) else { return }
        files.insert(u, at: 0)
    }
    func remove(_ url: URL) { files.removeAll { $0 == url } }
    func chooseFiles() {
        let picker = NSOpenPanel()
        picker.canChooseFiles = true
        picker.canChooseDirectories = true
        picker.allowsMultipleSelection = true
        if picker.runModal() == .OK { picker.urls.forEach(add) }
    }
    private func updateBattery() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for source in sources {
            guard let dict = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let current = dict[kIOPSCurrentCapacityKey] as? Int else { continue }
            let maximum = dict[kIOPSMaxCapacityKey] as? Int ?? 100
            battery = maximum > 0 ? Int(Double(current) / Double(maximum) * 100) : current
            charging = dict[kIOPSIsChargingKey] as? Bool ?? false
            break
        }
    }
}
