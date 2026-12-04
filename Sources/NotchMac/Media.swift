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
    var imageURL: URL? {
        guard let u = URL(string: artwork), u.scheme == "https" else { return nil }
        return u
    }
}

/// Opt-in web integration. Only evaluates scripts in explicitly matched Yandex Music tabs.
final class MediaStore: ObservableObject {
    @Published var track: Track?
    @Published var status = "Подключите веб-версию Яндекс Музыки"
    @Published var enabled: Bool = UserDefaults.standard.bool(forKey: "webMedia") {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "webMedia")
            if !enabled { track = nil; status = "Интеграция выключена" }
            else { poll() }
        }
    }
    private var timer: Timer?
    private var busy = false
    private let queue = DispatchQueue(label: "notch.music")
    private var source: Browser?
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
        guard enabled, !busy else { return }
        let running = [Browser.chrome, .safari].filter {
            !NSRunningApplication.runningApplications(withBundleIdentifier: $0.id).isEmpty
        }
        guard !running.isEmpty else { track = nil; status = "Откройте Яндекс Музыку в Chrome или Safari"; return }
        busy = true
        queue.async { [weak self] in
            var found: (Track, Browser)?
            for b in running {
                guard let raw = Self.run(Self.readJS, in: b), let data = raw.data(using: .utf8),
                      let t = try? JSONDecoder().decode(Track.self, from: data) else { continue }
                if found == nil || t.playing { found = (t, b) }
                if t.playing { break }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                guard self.enabled else { return }
                self.track = found?.0
                self.source = found?.1
                self.status = found != nil ? "Яндекс Музыка · веб" : "Нет доступных данных. Проверьте вкладку и разрешения."
            }
        }
    }
    func toggle() {
        guard enabled, let b = source, track?.canControl == true, !busy else { return }
        busy = true
        queue.async { [weak self] in
            _ = Self.run("(() => {const a = [...document.querySelectorAll('audio,video')].find(x=>!x.paused)||[...document.querySelectorAll('audio,video')].find(x=>x.currentSrc); if(!a)return ''; if(a.paused)a.play().catch(()=>{});else a.pause();return 'ok';})()", in: b)
            DispatchQueue.main.async { self?.busy = false; self?.poll() }
        }
    }
    func seek(_ time: Double) {
        guard enabled, time.isFinite, let b = source, track?.canControl == true, !busy else { return }
        busy = true
        let safe = max(0, time)
        queue.async { [weak self] in
            _ = Self.run("(() => {const a=[...document.querySelectorAll('audio,video')].find(x=>!x.paused)||[...document.querySelectorAll('audio,video')].find(x=>x.currentSrc);if(!a||!Number.isFinite(a.duration))return '';a.currentTime=Math.min(a.duration,\(safe));return 'ok';})()", in: b)
            DispatchQueue.main.async { self?.busy = false; self?.poll() }
        }
    }
    func openMusic() {
        if let url = URL(string: "https://music.yandex.ru/") { NSWorkspace.shared.open(url) }
    }
}
