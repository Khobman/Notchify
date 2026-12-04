import SwiftUI

/// Dynamic-Island-style overlay: a compact "live activity" around the notch that
/// expands into full controls on hover.
struct NotchView: View {
    @ObservedObject var player: PlayerModel
    let notch: CGSize
    @State private var expanded = false
    @AppStorage("expandOnHover") private var expandOnHover = true

    private var np: NowPlaying { player.nowPlaying }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                NotchShape(cornerRadius: expanded ? 28 : 10)
                    .fill(.black)
                    .frame(width: expanded ? NotchWindowController.expandedSize.width : collapsedWidth,
                           height: expanded ? NotchWindowController.expandedSize.height : notch.height)
                    .shadow(color: .black.opacity(expanded ? 0.4 : 0), radius: 12, y: 6)

                if expanded { expandedContent.transition(.opacity) }
                else if np.state != .stopped { compactContent.transition(.opacity) }
            }
            .contentShape(Rectangle())
            .onHover { hovering in
                withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) { expanded = hovering && expandOnHover }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var collapsedWidth: CGFloat {
        np.state == .stopped ? notch.width : notch.width + 90
    }

    // Album art on the left wing, equaliser on the right wing.
    private var compactContent: some View {
        HStack {
            ArtworkView(image: player.artwork, size: notch.height - 10, radius: 5)
            Spacer()
            EqualizerView(active: np.isPlaying).frame(width: 18, height: notch.height - 14)
        }
        .padding(.horizontal, 12)
        .frame(width: collapsedWidth, height: notch.height)
    }

    private var expandedContent: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                ArtworkView(image: player.artwork, size: 72, radius: 12)
                VStack(alignment: .leading, spacing: 3) {
                    Text(np.title).font(.headline).lineLimit(1)
                    Text(np.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    Text(np.album).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                }
                Spacer()
                EqualizerView(active: np.isPlaying).frame(width: 24, height: 22)
            }
            ProgressScrubber(player: player)
            ControlsRow(player: player)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.top, notch.height + 6)
        .padding(.bottom, 14)
        .frame(width: NotchWindowController.expandedSize.width)
    }
}

struct ControlsRow: View {
    @ObservedObject var player: PlayerModel
    var body: some View {
        let np = player.nowPlaying
        HStack(spacing: 26) {
            IconButton("shuffle", active: np.shuffling, action: player.toggleShuffle)
            IconButton("backward.fill", action: player.previous)
            IconButton(np.isPlaying ? "pause.fill" : "play.fill", size: 22, action: player.playPause)
            IconButton("forward.fill", action: player.next)
            IconButton("repeat", active: np.repeating, action: player.toggleRepeat)
        }
    }
}

struct ProgressScrubber: View {
    @ObservedObject var player: PlayerModel
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            let np = player.nowPlaying
            let pos = np.livePosition(at: ctx.date)
            HStack(spacing: 8) {
                Text(format(pos)).font(.caption2.monospacedDigit())
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.2))
                        Capsule().fill(.white)
                            .frame(width: np.duration > 0 ? geo.size.width * pos / np.duration : 0)
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onEnded { v in
                        player.seek(to: max(0, min(1, v.location.x / geo.size.width)))
                    })
                }
                .frame(height: 4)
                Text(format(np.duration)).font(.caption2.monospacedDigit())
            }
        }
    }
    private func format(_ t: TimeInterval) -> String {
        String(format: "%d:%02d", Int(t) / 60, Int(t) % 60)
    }
}

struct IconButton: View {
    let name: String; let size: CGFloat; let active: Bool; let action: () -> Void
    init(_ name: String, size: CGFloat = 15, active: Bool = false, action: @escaping () -> Void) {
        self.name = name; self.size = size; self.active = active; self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: size, weight: .semibold))
                .foregroundStyle(active ? Color.green : .white)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
    }
}

struct ArtworkView: View {
    let image: NSImage?; let size: CGFloat; let radius: CGFloat
    var body: some View {
        Group {
            if let image { Image(nsImage: image).resizable() }
            else { Color.gray.opacity(0.3).overlay(Image(systemName: "music.note")) }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

struct EqualizerView: View {
    let active: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.12, paused: !active)) { ctx in
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<4) { i in
                    let t = ctx.date.timeIntervalSinceReferenceDate * (2 + Double(i))
                    Capsule().fill(.green)
                        .frame(height: active ? CGFloat(4 + 14 * abs(sin(t))) : 3)
                }
            }
            .animation(.easeOut(duration: 0.12), value: ctx.date)
        }
    }
}

/// Rectangle with square top corners (flush with the bezel) and rounded bottom corners.
struct NotchShape: Shape {
    var cornerRadius: CGFloat
    var animatableData: CGFloat {
        get { cornerRadius } set { cornerRadius = newValue }
    }
    func path(in r: CGRect) -> Path {
        UnevenRoundedRectangle(bottomLeadingRadius: cornerRadius, bottomTrailingRadius: cornerRadius,
                               style: .continuous).path(in: r)
    }
}
