import SwiftUI

/// Dynamic-Island-style overlay: a compact "live activity" around the notch that
/// expands into full controls on hover.
struct NotchView: View {
    @ObservedObject var player: PlayerModel
    @ObservedObject var state: NotchState
    let notch: CGSize
    /// Brief "peek" when the track changes, like a Live Activity update.
    @State private var peeking = false
    @AppStorage(ArtworkStyle.storageKey, store: SharedStore.defaults) private var style: ArtworkStyle = .vinyl

    private var expanded: Bool { state.expanded }
    private let hasNotch = NSScreen.builtIn != nil

    private var np: NowPlaying { player.nowPlaying }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                NotchShape(cornerRadius: expanded ? 28 : 10)
                    .fill(.black)
                    // Without a physical notch, hide the pill entirely when nothing is playing.
                    .opacity(!hasNotch && np.state == .stopped && !expanded ? 0 : 1)
                    .frame(width: expanded ? NotchWindowController.expandedSize.width : collapsedWidth,
                           height: expanded ? NotchWindowController.expandedSize.height : notch.height)
                    .overlay(alignment: .top) {
                        // Faint wash of the album colour at the bottom of the expanded island.
                        if expanded {
                            NotchShape(cornerRadius: 28)
                                .fill(LinearGradient(colors: [.clear, player.palette.accent.opacity(0.18)],
                                                     startPoint: .top, endPoint: .bottom))
                                .transition(.opacity)
                        }
                    }
                    .shadow(color: .black.opacity(expanded ? 0.4 : 0), radius: 12, y: 6)

                if expanded { expandedContent.transition(.opacity) }
                else if np.state != .stopped { compactContent.transition(.opacity) }
            }
            .onTapGesture {
                if !expanded { withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) { state.expanded = true } }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.albumPalette, player.palette)
        .onAppear { state.hitSize = CGSize(width: collapsedWidth, height: notch.height) }
        .onChange(of: collapsedWidth) { _, w in state.hitSize = CGSize(width: w, height: notch.height) }
        .onChange(of: np.trackID) { _, id in
            guard !id.isEmpty, !expanded else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { peeking = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { peeking = false }
            }
        }
    }

    private var collapsedWidth: CGFloat {
        if np.state == .stopped { return hasNotch ? notch.width : 0 }
        return notch.width + (peeking ? 240 : 90)
    }

    // Album art on the left wing, equaliser on the right wing.
    private var compactContent: some View {
        HStack {
            // Sleeve is too wide for the notch wing, so it shows as a record there.
            ArtworkView(image: player.artwork, size: notch.height - 8, radius: 5,
                        style: style == .cover ? .cover : .vinyl,
                        isPlaying: np.isPlaying, trackID: np.trackID)
            if peeking {
                Text(np.title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                    .lineLimit(1).transition(.opacity)
            }
            Spacer()
            EqualizerView(active: np.isPlaying).frame(width: 18, height: notch.height - 14)
        }
        .padding(.horizontal, 12)
        .frame(width: collapsedWidth, height: notch.height)
    }

    private var expandedContent: some View {
        VStack(spacing: 10) {
            HStack(spacing: 16) {
                ArtworkView(image: player.artwork, size: 84, radius: 14, style: style,
                            isPlaying: np.isPlaying, trackID: np.trackID)
                    .background(
                        // Soft glow in the album's colour behind the art.
                        Circle().fill(player.palette.accent.opacity(0.35))
                            .frame(width: 120, height: 120).blur(radius: 30)
                    )
                    .animation(.spring(response: 0.5, dampingFraction: 0.8), value: np.trackID)
                VStack(alignment: .leading, spacing: 3) {
                    Text(np.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                        .contentTransition(.opacity)
                    Text(np.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    Text(np.album).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                }
                .animation(.easeInOut(duration: 0.25), value: np.trackID)
                Spacer(minLength: 0)
                EqualizerView(active: np.isPlaying).frame(width: 24, height: 22)
            }
            ProgressScrubber(player: player)
            ControlsRow(player: player)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.top, notch.height + 4)
        .padding(.bottom, 12)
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
    @Environment(\.albumPalette) private var palette
    @State private var dragFraction: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            let np = player.nowPlaying
            let live = np.duration > 0 ? np.livePosition(at: ctx.date) / np.duration : 0
            let fraction = dragFraction ?? live
            HStack(spacing: 8) {
                Text(format(fraction * np.duration)).font(.caption2.monospacedDigit())
                    .frame(width: 34, alignment: .trailing)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.quaternary)
                        Capsule()
                            .fill(LinearGradient(colors: [palette.accent.opacity(0.8), palette.accent],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width * fraction)
                            .shadow(color: palette.accent.opacity(0.6), radius: 4)
                    }
                    .frame(height: dragFraction == nil ? 4 : 7)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { v in dragFraction = clamp(v.location.x / geo.size.width) }
                        .onEnded { v in
                            player.seek(to: clamp(v.location.x / geo.size.width))
                            dragFraction = nil
                        })
                    .animation(.easeOut(duration: 0.15), value: dragFraction == nil)
                }
                .frame(height: 12)
                Text(format(np.duration)).font(.caption2.monospacedDigit())
                    .frame(width: 34, alignment: .leading)
            }
            .disabled(np.duration == 0)
        }
    }
    private func clamp(_ x: Double) -> Double { max(0, min(1, x)) }
    private func format(_ t: TimeInterval) -> String {
        let t = max(0, t.isFinite ? t : 0)
        return String(format: "%d:%02d", Int(t) / 60, Int(t) % 60)
    }
}

struct IconButton: View {
    @Environment(\.albumPalette) private var palette
    let name: String; let size: CGFloat; let active: Bool; let action: () -> Void
    init(_ name: String, size: CGFloat = 15, active: Bool = false, action: @escaping () -> Void) {
        self.name = name; self.size = size; self.active = active; self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: size, weight: .semibold))
                .foregroundStyle(active ? AnyShapeStyle(palette.accent) : AnyShapeStyle(.primary))
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
    }
}

struct EqualizerView: View {
    let active: Bool
    @Environment(\.albumPalette) private var palette
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.12, paused: !active)) { ctx in
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<4) { i in
                    let t = ctx.date.timeIntervalSinceReferenceDate * (2 + Double(i))
                    Capsule().fill(palette.accent)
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
