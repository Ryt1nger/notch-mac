import AppKit
import SwiftUI
import Combine

struct Track: Codable, Equatable {
    let title: String
    let artist: String
    let artwork: String
    let playing: Bool
    let position: Double
    let duration: Double
    let canControl: Bool
    var artworkData: Data? = nil
    var nativeBundle: String? = nil
    var sourceName: String? = nil
    var commands: [Int]? = nil
    var imageURL: URL? {
        guard let u = URL(string: artwork), u.scheme == "https" else { return nil }
        return u
    }
}

/// Opt-in web integration. Only evaluates scripts in explicitly matched Yandex Music tabs.
final class MediaStore: ObservableObject {
    @Published var track: Track?
    @Published var status = "Ожидание системного плеера"
    @Published var enabled: Bool = UserDefaults.standard.bool(forKey: "webMedia") {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "webMedia")
            if !enabled && track?.nativeBundle == nil { track = nil }
            poll()
        }
    }
    private var timer: Timer?
    private var busy = false
    private let queue = DispatchQueue(label: "notch.music")
    private var source: Browser?
    private static let musicBundleIdentifiers = [
        "ru.yandex.desktop.music",
        "com.yandex.desktop.music"
    ]
    enum Browser: String {
        case chrome = "Google Chrome", safari = "Safari"
        var id: String { self == .chrome ? "com.google.Chrome" : "com.apple.Safari" }
    }
    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.poll() }
        poll()
    }
    private static let readJS = """
    (() => {
      const ms = navigator.mediaSession;
      const m = ms && ms.metadata;
      const elements = Array.from(document.querySelectorAll('audio,video'));
      const a = elements.find(e => !e.paused && !e.ended) || elements.find(e => e.currentSrc);
      if (!m && !a) return '';
      return JSON.stringify({
        title: m?.title || document.title,
        artist: m?.artist || '',
        artwork: m?.artwork?.slice(-1)[0]?.src || '',
        playing: ms?.playbackState === 'playing' || (ms?.playbackState !== 'paused' && !!a && !a.paused && !a.ended),
        position: Number.isFinite(a?.currentTime) ? a.currentTime : 0,
        duration: Number.isFinite(a?.duration) ? a.duration : 0,
        canControl: !!a
      });
    })()
    """
    private static func run(_ js: String, in browser: Browser) -> String? {
        let literal = js.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
        let evaluate = browser == .chrome
            ? "execute t javascript \"" + literal + "\""
            : "do JavaScript \"" + literal + "\" in t"
        let script = """
        with timeout of 5 seconds
          tell application "\(browser.rawValue)"
            repeat with w in windows
              repeat with t in tabs of w
                set u to URL of t
                if u starts with "https://music.yandex.ru/" or u starts with "https://music.yandex.com/" or u starts with "https://music.yandex.kz/" or u starts with "https://music.yandex.by/" then
                  set resultText to \(evaluate)
                  if resultText is not missing value and resultText is not "" then return resultText
                end if
              end repeat
            end repeat
          end tell
        end timeout
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch { return nil }
    }
    func poll() {
        guard !busy else { return }
        let webEnabled = enabled
        let running = [Browser.chrome, .safari].filter {
            !NSRunningApplication.runningApplications(withBundleIdentifier: $0.id).isEmpty
        }
        busy = true
        queue.async { [weak self] in
            let native = NativeMedia.read()
            var found: (Track, Browser)?
            if webEnabled && native?.playing != true {
            for b in running {
                guard let raw = Self.run(Self.readJS, in: b), let data = raw.data(using: .utf8),
                      let t = try? JSONDecoder().decode(Track.self, from: data) else { continue }
                if found == nil || t.playing { found = (t, b) }
                if t.playing { break }
            }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                let web = self.enabled ? found : nil
                if let native, native.playing || web?.0.playing != true {
                    self.track = native; self.source = nil
                    self.status = native.sourceName ?? "Системный плеер"
                } else if let web {
                    self.track = web.0; self.source = web.1; self.status = "Яндекс Музыка · веб"
                } else {
                    self.track = nil; self.source = nil
                    self.status = NativeMedia.available ? "Запустите трек в Яндекс Музыке" : "Системный адаптер недоступен. Пересоберите приложение."
                }
            }
        }
    }
    func toggle() {
        if let t = track, t.nativeBundle != nil {
            let ids = t.commands ?? []
            let command = ids.contains(2) ? 2 : (t.playing ? 1 : 0)
            if ids.contains(command) { nativeAction(["send", String(command)]) }
            return
        }
        guard enabled, let b = source, track?.canControl == true, !busy else { return }
        busy = true
        queue.async { [weak self] in
            _ = Self.run("(() => {const a = [...document.querySelectorAll('audio,video')].find(x=>!x.paused)||[...document.querySelectorAll('audio,video')].find(x=>x.currentSrc); if(!a)return ''; if(a.paused)a.play().catch(()=>{});else a.pause();return 'ok';})()", in: b)
            DispatchQueue.main.async { self?.busy = false; self?.poll() }
        }
    }
    func seek(_ time: Double) {
        guard time.isFinite, time >= 0 else { return }
        if let t = track, t.nativeBundle != nil {
            guard t.canControl, t.duration > 0 else { return }
            let micros = Int64(min(time, t.duration, 86400) * 1_000_000)
            nativeAction(["seek", String(max(1, micros))]); return
        }
        guard enabled, time.isFinite, let b = source, track?.canControl == true, !busy else { return }
        busy = true
        let safe = max(0, time)
        queue.async { [weak self] in
            _ = Self.run("(() => {const a=[...document.querySelectorAll('audio,video')].find(x=>!x.paused)||[...document.querySelectorAll('audio,video')].find(x=>x.currentSrc);if(!a||!Number.isFinite(a.duration))return '';a.currentTime=Math.min(a.duration,\(safe));return 'ok';})()", in: b)
            DispatchQueue.main.async { self?.busy = false; self?.poll() }
        }
    }
    func skip(next: Bool) {
        let id = next ? 4 : 5
        guard let t = track, t.nativeBundle != nil, t.commands?.contains(id) == true else { return }
        nativeAction(["send", String(id)])
    }
    private func nativeAction(_ args: [String]) {
        guard !busy, let bundle = track?.nativeBundle else { return }
        busy = true
        queue.async { [weak self] in
            if NativeMedia.read()?.nativeBundle == bundle { _ = NativeMedia.run(args) }
            DispatchQueue.main.async { self?.busy = false; self?.poll() }
        }
    }
    func openMusic() {
        if let app = NSWorkspace.shared.runningApplications.first(where: { ($0.localizedName ?? "").lowercased().contains("яндекс музыка") || ($0.localizedName ?? "").lowercased().contains("yandex music") }) {
            app.activate(); return
        }
        let workspace = NSWorkspace.shared
        if let appURL = Self.musicBundleIdentifiers.compactMap({ workspace.urlForApplication(withBundleIdentifier: $0) }).first
            ?? Self.installedMusicApplicationURL() {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            workspace.openApplication(at: appURL, configuration: configuration)
            return
        }
        if let url = URL(string: "https://music.yandex.ru/") { NSWorkspace.shared.open(url) }
    }

    private static func installedMusicApplicationURL() -> URL? {
        let homeApplications = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        let folders = [homeApplications, URL(fileURLWithPath: "/Applications", isDirectory: true)]
        let names = ["Yandex Music.app", "Яндекс Музыка.app"]
        return folders.lazy.flatMap { folder in
            names.lazy.map { folder.appendingPathComponent($0, isDirectory: true) }
        }.first { FileManager.default.fileExists(atPath: $0.path) }
    }
}
