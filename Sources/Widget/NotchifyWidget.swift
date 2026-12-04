import WidgetKit
import SwiftUI
import AppIntents

struct Entry: TimelineEntry {
    let date: Date
    let nowPlaying: NowPlaying
    let artwork: NSImage?
    var palette: AlbumPalette = SharedStore.loadPalette()
    var style: ArtworkStyle = .current
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, nowPlaying: .init(title: "Song Title", artist: "Artist", state: .playing), artwork: nil)
    }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, nowPlaying: SharedStore.load(),
                         artwork: SharedStore.loadArtworkData().flatMap(NSImage.init(data:))))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        // The app writes state and artwork to the shared container and reloads us on changes.
        let art = SharedStore.loadArtworkData().flatMap(NSImage.init(data:))
        let entry = Entry(date: .now, nowPlaying: SharedStore.load(), artwork: art)
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(15 * 60))))
    }
}

struct NotchifyWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry
    private var np: NowPlaying { entry.nowPlaying }
    private var palette: AlbumPalette { entry.palette }
    private var style: ArtworkStyle { entry.style }

    var body: some View {
        Group {
            switch family {
            case .systemSmall: small
            case .systemLarge: large
            default: medium
            }
        }
        .containerBackground(for: .widget) {
            if family == .systemSmall {
                // Small widget is the cover itself, full bleed.
                ZStack {
                    if let art = entry.artwork {
                        Image(nsImage: art).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                    } else {
                        LinearGradient(colors: [palette.accent, palette.background],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                    LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                }
            } else {
                AmbientArtwork(image: entry.artwork, palette: palette, blur: 40, dim: 0.4)
            }
        }
        .foregroundStyle(.white)
        .environment(\.albumPalette, palette)
    }

    /// Widgets can't animate continuously, so the record is drawn at a still angle.
    private func artwork(_ size: CGFloat) -> some View {
        ArtworkView(image: entry.artwork, size: size, radius: size * 0.1, style: style,
                    isPlaying: np.isPlaying, animated: false)
    }

    private var title: String { np.title.isEmpty ? "Not playing" : np.title }

    private var small: some View {
        VStack(alignment: .leading, spacing: 2) {
            Spacer(minLength: 0)
            Text(title).font(.system(size: 14, weight: .bold)).lineLimit(1)
            Text(np.artist).font(.caption).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
            buttons(size: 14).padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var medium: some View {
        HStack(spacing: 14) {
            artwork(style == .sleeve ? 96 : 118)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 15, weight: .bold)).lineLimit(2)
                Text(np.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Text(np.album).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                Spacer(minLength: 0)
                progress
                buttons(size: 15)
            }
        }
    }

    private var large: some View {
        VStack(spacing: 12) {
            artwork(style == .sleeve ? 170 : 210)
                .frame(maxWidth: .infinity)
            VStack(spacing: 3) {
                Text(title).font(.system(size: 18, weight: .bold)).lineLimit(1)
                Text(np.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            progress
            buttons(size: 18)
        }
    }

    @ViewBuilder private var progress: some View {
        if np.isPlaying, np.duration > 0 {
            let start = np.updatedAt.addingTimeInterval(-np.position)
            ProgressView(timerInterval: start...start.addingTimeInterval(np.duration),
                         countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(palette.accent)
        }
    }

    private func buttons(size: CGFloat) -> some View {
        HStack(spacing: size * 1.3) {
            Button(intent: PreviousTrackIntent()) { Image(systemName: "backward.fill") }
            Button(intent: PlayPauseIntent()) { Image(systemName: np.isPlaying ? "pause.fill" : "play.fill") }
            Button(intent: NextTrackIntent()) { Image(systemName: "forward.fill") }
        }
        .buttonStyle(.plain)
        .font(.system(size: size, weight: .semibold))
    }
}

@main
struct NotchifyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NotchifyNowPlaying", provider: Provider()) { entry in
            NotchifyWidgetView(entry: entry)
        }
        .configurationDisplayName("Spotify Now Playing")
        .description("Album art and playback controls for Spotify.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
