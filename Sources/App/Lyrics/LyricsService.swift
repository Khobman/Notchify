import Foundation

struct LyricLine: Identifiable, Equatable {
    let id: Int
    let time: TimeInterval
    let text: String
}

enum Lyrics: Equatable {
    case idle
    case loading
    case synced([LyricLine])
    case plain([String])
    case instrumental
    case notFound
    /// Couldn't reach the lyrics service (offline, timeout). Retried automatically.
    case unavailable
    /// Spotify is playing an ad.
    case advert

    /// Index of the line being sung at `position`, or nil before the first line.
    func currentIndex(at position: TimeInterval) -> Int? {
        guard case .synced(let lines) = self, !lines.isEmpty else { return nil }
        // Show the next line a touch early so it feels in time with the vocals.
        let t = position + 0.25
        var lo = 0, hi = lines.count - 1, found: Int?
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].time <= t { found = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return found
    }
}

/// Fetches lyrics from LRCLIB (lrclib.net), a free, open lyrics database with
/// time-synced lyrics. Spotify's own lyrics API is private, so this is the workaround.
actor LyricsService {
    static let shared = LyricsService()

    private var cache: [String: Lyrics] = [:]
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 8
        config.httpAdditionalHeaders = [
            // LRCLIB asks clients to identify themselves.
            "User-Agent": "Notchify/0.1 (https://github.com/Khobman/Notchify)"
        ]
        return URLSession(configuration: config)
    }()

    private struct Record: Decodable {
        let trackName: String?
        let artistName: String?
        let duration: Double?
        let instrumental: Bool?
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    /// `.notFound` is only cached when LRCLIB actually answered; offline or timed-out
    /// lookups return `.unavailable` and are retried next time.
    func lyrics(for track: NowPlaying) async -> Lyrics {
        let key = track.trackID.isEmpty ? "\(track.artist)|\(track.title)" : track.trackID
        if let cached = cache[key] { return cached }

        reachedServer = false
        var result = await exactMatch(track) ?? .notFound
        if result == .notFound { result = await searchMatch(track) ?? .notFound }
        if result == .notFound && !reachedServer { return .unavailable }
        cache[key] = result
        return result
    }

    /// Set when any request got an HTTP answer (even a 404).
    private var reachedServer = false

    private func get(_ url: URL) async -> (Data, Int)? {
        guard let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse else { return nil }
        reachedServer = true
        return (data, http.statusCode)
    }

    /// GET /api/get: best match by title, artist, album and duration (±2 s).
    private func exactMatch(_ track: NowPlaying) async -> Lyrics? {
        var c = URLComponents(string: "https://lrclib.net/api/get")!
        c.queryItems = [
            .init(name: "track_name", value: track.title),
            .init(name: "artist_name", value: Self.primaryArtist(track.artist)),
            .init(name: "album_name", value: track.album),
            .init(name: "duration", value: String(Int(track.duration.rounded()))),
        ]
        guard let url = c.url, let (data, status) = await get(url), status == 200,
              let record = try? JSONDecoder().decode(Record.self, from: data) else { return nil }
        return Self.lyrics(from: record)
    }

    /// GET /api/search with a cleaned-up title, for remasters, "feat." credits and the like.
    private func searchMatch(_ track: NowPlaying) async -> Lyrics? {
        var c = URLComponents(string: "https://lrclib.net/api/search")!
        c.queryItems = [
            .init(name: "track_name", value: Self.cleanTitle(track.title)),
            .init(name: "artist_name", value: Self.primaryArtist(track.artist)),
        ]
        guard let url = c.url, let (data, status) = await get(url), status == 200,
              let records = try? JSONDecoder().decode([Record].self, from: data) else { return nil }
        let close = records.filter { abs(($0.duration ?? 0) - track.duration) <= 4 }
        let best = close.first { $0.syncedLyrics != nil } ?? close.first ?? records.first { $0.syncedLyrics != nil }
        return best.flatMap(Self.lyrics(from:))
    }

    private static func lyrics(from r: Record) -> Lyrics? {
        if r.instrumental == true { return .instrumental }
        if let synced = r.syncedLyrics, case let lines = parseLRC(synced), !lines.isEmpty { return .synced(lines) }
        if let plain = r.plainLyrics?.split(separator: "\n", omittingEmptySubsequences: false).map(String.init),
           plain.contains(where: { !$0.isEmpty }) {
            return .plain(plain)
        }
        return nil
    }

    /// Parses LRC lines like "[01:23.45] words", including several timestamps on one line.
    static func parseLRC(_ text: String) -> [LyricLine] {
        let regex = try! NSRegularExpression(pattern: #"\[(\d{1,2}):(\d{2}(?:[.:]\d{1,3})?)\]"#)
        var entries: [(TimeInterval, String)] = []
        for raw in text.split(separator: "\n") {
            let line = String(raw)
            let ns = line as NSString
            let matches = regex.matches(in: line, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }
            let words = ns.substring(from: last.range.location + last.range.length)
                .trimmingCharacters(in: .whitespaces)
            for m in matches {
                let minutes = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let seconds = Double(ns.substring(with: m.range(at: 2)).replacingOccurrences(of: ":", with: ".")) ?? 0
                entries.append((minutes * 60 + seconds, words))
            }
        }
        return entries.sorted { $0.0 < $1.0 }.enumerated().map { LyricLine(id: $0.offset, time: $0.element.0, text: $0.element.1) }
    }

    /// "Song - Remastered 2011" / "Song (feat. X)" → "Song".
    static func cleanTitle(_ title: String) -> String {
        var t = title
        if let r = t.range(of: " - ") { t = String(t[..<r.lowerBound]) }
        if let r = t.range(of: #"\s*[\(\[](feat|ft|with)\.?.*$"#, options: [.regularExpression, .caseInsensitive]) {
            t.removeSubrange(r)
        }
        return t.trimmingCharacters(in: .whitespaces)
    }

    /// Spotify joins multiple artists with ", ". LRCLIB matches best on the first.
    static func primaryArtist(_ artist: String) -> String {
        artist.components(separatedBy: ", ").first ?? artist
    }
}
