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

    /// Spotify Free plays ads as tracks with IDs like "spotify:ad:…".
    var isAdvert: Bool { trackID.hasPrefix("spotify:ad:") }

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

    /// Album art is written to the shared container by the app so the widget
    /// doesn't need network access.
    static var artworkFile: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent("artwork.jpg")
    }

    static func saveArtwork(_ data: Data?) {
        guard let url = artworkFile else { return }
        if let data { try? data.write(to: url, options: .atomic) }
        else { try? FileManager.default.removeItem(at: url) }
    }

    static func loadArtworkData() -> Data? {
        artworkFile.flatMap { try? Data(contentsOf: $0) }
    }

    private static let paletteKey = "albumPalette"

    static func savePalette(_ palette: AlbumPalette) {
        guard let data = try? JSONEncoder().encode(palette) else { return }
        defaults?.set(data, forKey: paletteKey)
    }

    static func loadPalette() -> AlbumPalette {
        guard let data = defaults?.data(forKey: paletteKey),
              let value = try? JSONDecoder().decode(AlbumPalette.self, from: data) else { return .fallback }
        return value
    }

    static func load() -> NowPlaying {
        guard let data = defaults?.data(forKey: key),
              let value = try? JSONDecoder().decode(NowPlaying.self, from: data) else { return .empty }
        return value
    }
}
