import WidgetKit
import SwiftUI
import AppIntents

struct Entry: TimelineEntry {
    let date: Date
    let nowPlaying: NowPlaying
    let artwork: NSImage?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, nowPlaying: .init(title: "Song Title", artist: "Artist", state: .playing), artwork: nil)
    }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, nowPlaying: SharedStore.load(), artwork: nil))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let np = SpotifyScript.fetch() ?? SharedStore.load()
        Task {
            var art: NSImage?
            if let url = np.artworkURL, let data = try? await URLSession.shared.data(from: url).0 {
                art = NSImage(data: data)
            }
            let entry = Entry(date: .now, nowPlaying: np, artwork: art)
            // The app reloads timelines on track changes; this is just a fallback refresh.
            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(60))))
        }
    }
}

struct NotchifyWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry
    private var np: NowPlaying { entry.nowPlaying }

    var body: some View {
        Group {
            switch family {
            case .systemSmall: small
            default: medium
            }
        }
        .containerBackground(for: .widget) {
            ZStack {
                if let art = entry.artwork { Image(nsImage: art).resizable().blur(radius: 40) }
                Color.black.opacity(0.55)
            }
        }
        .foregroundStyle(.white)
    }

    private var art: some View {
        ArtTile(image: entry.artwork)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            art.frame(width: 56, height: 56)
            Text(np.title.isEmpty ? "Not playing" : np.title).font(.headline).lineLimit(1)
            Text(np.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 0)
            buttons
        }
    }

    private var medium: some View {
        HStack(spacing: 14) {
            art.frame(width: 110, height: 110)
            VStack(alignment: .leading, spacing: 4) {
                Text(np.title.isEmpty ? "Not playing" : np.title).font(.headline).lineLimit(2)
                Text(np.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Text(np.album).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                Spacer(minLength: 0)
                if np.isPlaying, np.duration > 0 {
                    ProgressView(timerInterval: entry.date.addingTimeInterval(-np.position)...entry.date.addingTimeInterval(np.duration - np.position),
                                 countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                        .tint(.green)
                }
                buttons
            }
        }
    }

    private var buttons: some View {
        HStack(spacing: 18) {
            Button(intent: PreviousTrackIntent()) { Image(systemName: "backward.fill") }
            Button(intent: PlayPauseIntent()) { Image(systemName: np.isPlaying ? "pause.fill" : "play.fill") }
            Button(intent: NextTrackIntent()) { Image(systemName: "forward.fill") }
        }
        .buttonStyle(.plain)
        .font(.system(size: 15, weight: .semibold))
    }
}

struct ArtTile: View {
    let image: NSImage?
    var body: some View {
        Group {
            if let image { Image(nsImage: image).resizable().aspectRatio(contentMode: .fill) }
            else { Color.gray.opacity(0.3).overlay(Image(systemName: "music.note")) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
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
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
