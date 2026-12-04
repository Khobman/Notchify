import SwiftUI
import WidgetKit

/// Single source of truth for playback state in the app.
/// Spotify broadcasts `com.spotify.client.PlaybackStateChanged` on every change,
/// so we refresh on that instead of polling hard.
@MainActor
final class PlayerModel: ObservableObject {
    @Published private(set) var nowPlaying: NowPlaying = .empty
    @Published var artwork: NSImage?

    private var lastArtworkURL: URL?
    private var timer: Timer?

    func start() {
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        // Slow safety-net poll to catch seeks and volume changes.
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    func refresh() {
        let np = SpotifyScript.fetch() ?? .empty
        guard np != nowPlaying else { return }
        let trackChanged = np.trackID != nowPlaying.trackID || np.state != nowPlaying.state
        nowPlaying = np
        SharedStore.save(np)
        if trackChanged { WidgetCenter.shared.reloadAllTimelines() }
        loadArtwork(np.artworkURL)
    }

    // MARK: Controls

    func playPause() { SpotifyScript.send(.playpause); refreshSoon() }
    func next() { SpotifyScript.send(.next); refreshSoon() }
    func previous() { SpotifyScript.send(.previous); refreshSoon() }
    func seek(to fraction: Double) {
        SpotifyScript.seek(to: fraction * nowPlaying.duration); refreshSoon()
    }
    func setVolume(_ v: Int) { SpotifyScript.setVolume(v); refreshSoon() }
    func toggleShuffle() { SpotifyScript.setShuffle(!nowPlaying.shuffling); refreshSoon() }
    func toggleRepeat() { SpotifyScript.setRepeat(!nowPlaying.repeating); refreshSoon() }

    private func refreshSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.refresh() }
    }

    private func loadArtwork(_ url: URL?) {
        guard url != lastArtworkURL else { return }
        lastArtworkURL = url
        guard let url else { artwork = nil; return }
        Task {
            let data = try? await URLSession.shared.data(from: url).0
            if url == lastArtworkURL { artwork = data.flatMap(NSImage.init(data:)) }
        }
    }
}
