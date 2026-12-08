import SwiftUI
import WidgetKit

/// Single source of truth for playback state in the app.
/// Spotify broadcasts `com.spotify.client.PlaybackStateChanged` on every change,
/// so we refresh on that and only poll slowly as a safety net.
@MainActor
final class PlayerModel: ObservableObject {
    @Published private(set) var nowPlaying: NowPlaying = .empty
    @Published private(set) var artwork: NSImage?
    /// Colours sampled from the current cover, animated between tracks.
    @Published private(set) var palette: AlbumPalette = SharedStore.loadPalette()
    /// Lyrics for the current track, fetched once per track.
    @Published private(set) var lyrics: Lyrics = .idle
    private var lyricsTask: Task<Void, Never>?

    private var lastArtworkURL: URL?
    private var timer: Timer?
    private var refreshPending = false
    private var volumeWork: DispatchWorkItem?

    func start() {
        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(
            forName: Notification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }

        // Commands coming from widget buttons.
        for command in SpotifyScript.Command.allCases {
            distributed.addObserver(forName: command.notificationName, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.perform(command) }
            }
        }

        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        timer?.tolerance = 1
        refresh()
    }

    func refresh() {
        guard !refreshPending else { return }
        refreshPending = true
        SpotifyScript.fetch { [weak self] np in
            guard let self else { return }
            self.refreshPending = false
            self.apply(np ?? .empty)
        }
    }

    private func apply(_ np: NowPlaying) {
        // Ignore tiny position drift so views don't re-render every poll.
        var comparable = np
        comparable.updatedAt = nowPlaying.updatedAt
        if abs(np.livePosition() - nowPlaying.livePosition()) < 1.5 { comparable.position = nowPlaying.position }
        guard comparable != nowPlaying else { return }

        let reloadWidget = np.trackID != nowPlaying.trackID || np.state != nowPlaying.state
        let trackChanged = np.trackID != nowPlaying.trackID
        nowPlaying = np
        SharedStore.save(np)
        if trackChanged { loadLyrics(for: np) }
        loadArtwork(np.artworkURL, reloadWidget: reloadWidget)
        if reloadWidget { WidgetCenter.shared.reloadAllTimelines() }
    }

    private func loadLyrics(for track: NowPlaying) {
        lyricsTask?.cancel()
        let enabled = UserDefaults.standard.object(forKey: "lyricsEnabled") as? Bool ?? true
        guard enabled, !track.title.isEmpty, track.duration > 0 else { lyrics = .idle; return }
        if track.isAdvert { lyrics = .advert; return }
        lyrics = .loading
        lyricsTask = Task { [weak self] in
            // Up to three tries if the network is down, backing off 5 s then 20 s.
            for (attempt, delay) in [0.0, 5, 20].enumerated() {
                if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
                let result = await LyricsService.shared.lyrics(for: track)
                guard !Task.isCancelled, let self, self.nowPlaying.trackID == track.trackID else { return }
                if result != .unavailable || attempt == 2 {
                    withAnimation(.easeInOut(duration: 0.3)) { self.lyrics = result }
                    return
                }
            }
        }
    }

    // MARK: Controls (optimistic: the UI updates instantly, then confirms with Spotify)

    func perform(_ command: SpotifyScript.Command) {
        switch command {
        case .playpause: playPause()
        case .play: SpotifyScript.send(.play); refreshSoon()
        case .pause: SpotifyScript.send(.pause); refreshSoon()
        case .next: next()
        case .previous: previous()
        }
    }

    func playPause() {
        var np = nowPlaying
        if np.state != .stopped {
            np.position = np.livePosition()
            np.state = np.isPlaying ? .paused : .playing
            np.updatedAt = .now
            nowPlaying = np
        }
        SpotifyScript.send(.playpause)
        refreshSoon()
    }

    func next() { SpotifyScript.send(.next); refreshSoon() }
    func previous() { SpotifyScript.send(.previous); refreshSoon() }

    func seek(to fraction: Double) {
        seek(toSeconds: fraction * nowPlaying.duration)
    }

    func seek(toSeconds seconds: TimeInterval) {
        nowPlaying.position = seconds
        nowPlaying.updatedAt = .now
        SpotifyScript.seek(to: seconds)
        refreshSoon()
    }

    /// Updates instantly, but only sends to Spotify once the slider settles.
    func setVolume(_ v: Int) {
        nowPlaying.volume = v
        volumeWork?.cancel()
        let work = DispatchWorkItem { SpotifyScript.setVolume(v) }
        volumeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work)
    }

    func toggleShuffle() {
        nowPlaying.shuffling.toggle()
        SpotifyScript.setShuffle(nowPlaying.shuffling)
        refreshSoon()
    }

    func toggleRepeat() {
        nowPlaying.repeating.toggle()
        SpotifyScript.setRepeat(nowPlaying.repeating)
        refreshSoon()
    }

    private func refreshSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.refresh() }
    }

    /// Spotify hands out 640 px covers via AppleScript. Cached so skipping back and forth is instant.
    private static let artworkCache = NSCache<NSURL, NSData>()

    private static func fetchArtwork(_ url: URL) async -> Data? {
        if let cached = artworkCache.object(forKey: url as NSURL) { return cached as Data }
        guard let data = try? await URLSession.shared.data(from: url).0 else { return nil }
        artworkCache.setObject(data as NSData, forKey: url as NSURL)
        return data
    }

    private func loadArtwork(_ url: URL?, reloadWidget: Bool) {
        guard url != lastArtworkURL else { return }
        lastArtworkURL = url
        guard let url else {
            withAnimation(.easeInOut(duration: 0.4)) { artwork = nil; palette = .fallback }
            SharedStore.saveArtwork(nil)
            SharedStore.savePalette(.fallback)
            return
        }
        Task {
            let data = await Self.fetchArtwork(url)
            guard url == lastArtworkURL else { return }
            let image = data.flatMap(NSImage.init(data:))
            let newPalette = image.map(AlbumPalette.extract(from:)) ?? .fallback
            withAnimation(.easeInOut(duration: 0.45)) {
                artwork = image
                palette = newPalette
            }
            SharedStore.saveArtwork(data)
            SharedStore.savePalette(newPalette)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
