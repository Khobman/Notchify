import Foundation

/// Snapshot of what Spotify is playing. Shared between the app and the widget
/// through the App Group container so the widget can render without polling Spotify.
struct NowPlaying: Codable, Equatable {
    enum State: String, Codable { case playing, paused, stopped }

    var trackID: String = ""
    var title: String = ""
    var artist: String = ""
    var album: String = ""
    var artworkURL: URL?
    var duration: TimeInterval = 0
    var position: TimeInterval = 0
    var state: State = .stopped
    var shuffling = false
    var repeating = false
    var volume: Int = 50
    var updatedAt = Date()

    var isPlaying: Bool { state == .playing }

    /// Position extrapolated from the last snapshot, so progress bars stay smooth.
    func livePosition(at date: Date = .now) -> TimeInterval {
        guard isPlaying else { return position }
        return min(duration, position + date.timeIntervalSince(updatedAt))
    }

    static let empty = NowPlaying()
}

enum SharedStore {
    static let groupID = "group.com.khobman.notchify"
    private static let key = "nowPlaying"

    static var defaults: UserDefaults? { UserDefaults(suiteName: groupID) }

    static func save(_ value: NowPlaying) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults?.set(data, forKey: key)
    }

    static func load() -> NowPlaying {
        guard let data = defaults?.data(forKey: key),
              let value = try? JSONDecoder().decode(NowPlaying.self, from: data) else { return .empty }
        return value
    }
}
