import AppKit
import Foundation

/// Reads the system's current Now Playing player. No account or network request is needed.
enum NativeMedia {
    private static var resources: URL? { Bundle.main.resourceURL }
    private static var script: URL? { resources?.appendingPathComponent("mediaremote-adapter.pl") }
    private static var framework: URL? {
        Bundle.main.privateFrameworksURL?.appendingPathComponent("MediaRemoteAdapter.framework")
    }
    static var available: Bool {
        guard let script, let framework else { return false }
        return FileManager.default.fileExists(atPath: script.path) && FileManager.default.fileExists(atPath: framework.path)
    }
    static func run(_ args: [String]) -> Data? {
        guard available, let script, let framework else { return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [script.path, framework.path] + args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
            let timeout = DispatchWorkItem { if p.isRunning { p.terminate() } }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 6, execute: timeout)
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            timeout.cancel()
            return p.terminationStatus == 0 ? data : nil
        } catch { return nil }
    }
    static func read() -> Track? {
        guard let data = run(["get", "--now"]),
              let raw = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return nil }
        return decode(raw)
    }
    /// Prefer the installed native player when it actually reports playing media.
    /// Use the global session otherwise; never fabricate a track from app state.
    static func readPreferred(bundleIdentifiers: [String]) -> Track? {
        let current = read()
        if let current, bundleIdentifiers.contains(current.nativeBundle ?? "") { return current }
        for identifier in bundleIdentifiers where !NSRunningApplication.runningApplications(withBundleIdentifier: identifier).isEmpty {
            guard let data = run(["get", "--now", "--bundle-id=" + identifier]),
                  let rows = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]]
            else { continue }
            if let track = rows.compactMap({ decode($0) }).first(where: { $0.playing }) {
                // Global MediaRemote commands must not accidentally control another player.
                if current?.nativeBundle == track.nativeBundle { return track }
                var readOnly = track
                readOnly.commands = []
                return Track(title: readOnly.title, artist: readOnly.artist, artwork: readOnly.artwork,
                             playing: readOnly.playing, position: readOnly.position, duration: readOnly.duration,
                             canControl: false, artworkData: readOnly.artworkData,
                             nativeBundle: readOnly.nativeBundle, sourceName: readOnly.sourceName, commands: [])
            }
        }
        return current
    }
    static func decode(_ raw: [String: Any]) -> Track? {
        guard let id = raw["bundleIdentifier"] as? String,
              let title = raw["title"] as? String, !title.isEmpty,
              let playing = raw["playing"] as? Bool else { return nil }
        let parent = raw["parentApplicationBundleIdentifier"] as? String
        let source = parent ?? id
        let commands = (raw["supportedCommands"] as? [[String: Any]] ?? []).compactMap { item -> Int? in
            guard item["enabled"] as? Bool == true else { return nil }
            return item["id"] as? Int
        }
        let art = (raw["artworkData"] as? String).flatMap { Data(base64Encoded: $0) }
        let duration = (raw["duration"] as? Double ?? 0)
        let position = (raw["elapsedTimeNow"] as? Double ?? raw["elapsedTime"] as? Double ?? 0)
        let label = NSRunningApplication.runningApplications(withBundleIdentifier: source).first?.localizedName ?? source
        return Track(title: title, artist: raw["artist"] as? String ?? "", artwork: "",
                     playing: playing, position: position.isFinite ? max(0, position) : 0,
                     duration: duration.isFinite ? max(0, duration) : 0,
                     canControl: !commands.isEmpty, artworkData: art, nativeBundle: id,
                     sourceName: label, commands: commands)
    }
}
