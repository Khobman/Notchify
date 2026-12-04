import Foundation

/// Talks to the local Spotify desktop app through its AppleScript dictionary.
/// This works offline, needs no login, and is the most reliable path on current macOS.
enum SpotifyScript {
    enum Command: String, CaseIterable {
        case playpause, play, pause
        case next = "next track"
        case previous = "previous track"

        /// Distributed notification the widget posts so the always-running app performs
        /// the command (widget extensions can't reliably send Apple Events themselves).
        var notificationName: Notification.Name {
            Notification.Name("com.khobman.notchify.command." + rawValue.replacingOccurrences(of: " ", with: "-"))
        }
    }

    /// All scripting happens on one serial queue: NSAppleScript isn't thread-safe,
    /// and a busy Spotify must never freeze the UI.
    static let queue = DispatchQueue(label: "com.khobman.notchify.applescript", qos: .userInitiated)

    static func send(_ command: Command) {
        queue.async { run("tell application \"Spotify\" to \(command.rawValue)") }
    }

    static func seek(to seconds: Double) {
        queue.async { run("tell application \"Spotify\" to set player position to \(seconds)") }
    }

    static func setVolume(_ value: Int) {
        queue.async { run("tell application \"Spotify\" to set sound volume to \(max(0, min(100, value)))") }
    }

    static func setShuffle(_ on: Bool) {
        queue.async { run("tell application \"Spotify\" to set shuffling to \(on)") }
    }

    static func setRepeat(_ on: Bool) {
        queue.async { run("tell application \"Spotify\" to set repeating to \(on)") }
    }

    /// Reads the full player state off the main thread and delivers it on the main queue.
    static func fetch(completion: @escaping (NowPlaying?) -> Void) {
        queue.async {
            let value = fetchSync()
            DispatchQueue.main.async { completion(value) }
        }
    }

    /// Reads the full player state in one round trip. Call on `queue`.
    static func fetchSync() -> NowPlaying? {
        let source = """
        if application "Spotify" is not running then return ""
        tell application "Spotify"
          set t to current track
          set sep to (ASCII character 31)
          return (id of t) & sep & (name of t) & sep & (artist of t) & sep & (album of t) & sep & (artwork url of t) & sep & ((duration of t) as text) & sep & (player position as text) & sep & (player state as text) & sep & (shuffling as text) & sep & (repeating as text) & sep & (sound volume as text)
        end tell
        """
        guard let raw = run(source), !raw.isEmpty else { return nil }
        let f = raw.components(separatedBy: "\u{1F}")
        guard f.count == 11 else { return nil }
        var np = NowPlaying()
        np.trackID = f[0]
        np.title = f[1]
        np.artist = f[2]
        np.album = f[3]
        np.artworkURL = URL(string: f[4])
        np.duration = (Double(f[5].replacingOccurrences(of: ",", with: ".")) ?? 0) / 1000
        np.position = Double(f[6].replacingOccurrences(of: ",", with: ".")) ?? 0
        np.state = NowPlaying.State(rawValue: f[7]) ?? .stopped
        np.shuffling = f[8] == "true"
        np.repeating = f[9] == "true"
        np.volume = Int(f[10]) ?? 50
        np.updatedAt = .now
        return np
    }

    @discardableResult
    private static func run(_ source: String) -> String? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error {
            // -600: Spotify not running, -1728: no current track. Both are normal.
            let code = error[NSAppleScript.errorNumber] as? Int ?? 0
            if code != -600 && code != -1728 { NSLog("Notchify AppleScript error: \(error)") }
        }
        return result?.stringValue
    }
}
