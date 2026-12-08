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

                if expanded {
                    expandedContent.transition(.asymmetric(
                        // Content settles in just after the shape opens, and leaves first on close.
                        insertion: .modifier(active: SoftReveal(progress: 0), identity: SoftReveal(progress: 1))
                            .animation(NotchMotion.content.delay(0.08)),
                        removal: .opacity.animation(.easeOut(duration: 0.12))))
                } else if np.state != .stopped {
                    compactContent.transition(.asymmetric(
                        insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.12)),
                        removal: .opacity.animation(.easeOut(duration: 0.08))))
                }
            }
            .onTapGesture {
                if !expanded { state.requestExpand?() }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.albumPalette, player.palette)
        .onAppear { state.hitSize = CGSize(width: collapsedWidth, height: notch.height) }
        .onChange(of: collapsedWidth) { _, w in state.hitSize = CGSize(width: w, height: notch.height) }
        .onChange(of: np.trackID) { _, id in
            guard !id.isEmpty, !expanded else { return }
            withAnimation(NotchMotion.open) { peeking = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
                withAnimation(NotchMotion.close) { peeking = false }
            }
        }
    }

    private var collapsedWidth: CGFloat {
        if np.state == .stopped { return hasNotch ? notch.width : 0 }
        return notch.width + (peeking ? 240 : 90) + (state.hud != nil ? 50 : 0)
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
            if let hud = state.hud {
                GestureHUDView(hud: hud).transition(.opacity.combined(with: .scale(scale: 0.8)))
            } else {
                EqualizerView(active: np.isPlaying).frame(width: 18, height: notch.height - 14)
            }
        }
        .padding(.horizontal, 12)
        .frame(width: collapsedWidth, height: notch.height)
    }

    private var expandedContent: some View {
        VStack(spacing: 10) {
            HStack(spacing: 16) {
                ArtworkView(image: player.artwork, size: 84, radius: 14, style: style,
                            isPlaying: np.isPlaying, trackID: np.trackID)
                    .onTapGesture {
                        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") {
                            NSWorkspace.shared.openApplication(at: url, configuration: .init())
                        }
                    }
                    .help("Open Spotify")
                    .background(
                        // Soft glow in the album's colour behind the art.
                        Circle().fill(player.palette.accent.opacity(0.35))
                            .frame(width: 120, height: 120).blur(radius: 30)
                    )
                    .animation(.spring(response: 0.5, dampingFraction: 0.8), value: np.trackID)
                // ZStack so the outgoing and incoming titles overlap instead of sitting side by side.
                ZStack(alignment: .leading) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(np.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                        Text(np.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        CurrentLyricLine(player: player, fallback: np.album)
                    }
                    .id(np.trackID)
                    .transition(.trackChange)
                }
                .animation(NotchMotion.content, value: np.trackID)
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
        // Gesture feedback sits in the empty band beside the notch.
        .overlay(alignment: .topTrailing) {
            if let hud = state.hud {
                GestureHUDView(hud: hud)
                    .frame(height: notch.height)
                    .padding(.trailing, 26)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
        }
    }
}

/// Small indicator for swipe-to-skip and scroll-for-volume.
struct GestureHUDView: View {
    let hud: GestureHUD
    @Environment(\.albumPalette) private var palette

    var body: some View {
        HStack(spacing: 6) {
            switch hud {
            case .volume(let v):
                Image(systemName: v == 0 ? "speaker.slash.fill" : v < 34 ? "speaker.wave.1.fill"
                                : v < 67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill")
                    .font(.system(size: 10, weight: .bold))
                    .frame(width: 16)
                    .contentTransition(.symbolEffect(.replace))
                Capsule().fill(.white.opacity(0.2))
                    .frame(width: 44, height: 4)
                    .overlay(alignment: .leading) {
                        Capsule().fill(palette.accent).frame(width: 44 * CGFloat(v) / 100, height: 4)
                    }
                    .animation(.easeOut(duration: 0.08), value: v)
            case .next:
                Image(systemName: "forward.fill").font(.system(size: 11, weight: .bold))
                    .symbolEffect(.bounce, value: hud)
            case .previous:
                Image(systemName: "backward.fill").font(.system(size: 11, weight: .bold))
                    .symbolEffect(.bounce, value: hud)
            }
        }
        .foregroundStyle(.white)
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
    @State private var hovering = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !player.nowPlaying.isPlaying || dragFraction != nil)) { ctx in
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
                    .frame(height: dragFraction == nil ? (hovering ? 6 : 4) : 8)
                    .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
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
    @State private var hovering = false
    init(_ name: String, size: CGFloat = 15, active: Bool = false, action: @escaping () -> Void) {
        self.name = name; self.size = size; self.active = active; self.action = action
    }
    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            action()
        } label: {
            Image(systemName: name).font(.system(size: size, weight: .semibold))
                .foregroundStyle(active ? AnyShapeStyle(palette.accent) : AnyShapeStyle(.primary))
                .contentTransition(.symbolEffect(.replace.downUp))
                .frame(width: size + 18, height: size + 18)
                .background(
                    Circle()
                        .fill(active ? AnyShapeStyle(palette.accent.opacity(0.22)) : AnyShapeStyle(.white.opacity(0.14)))
                        .opacity(hovering || active ? 1 : 0)
                )
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        // Short, linear-ish curves: anything springy here reads as lag.
        .onHover { h in withAnimation(.easeOut(duration: 0.1)) { hovering = h } }
        .animation(.easeOut(duration: 0.15), value: active)
    }
}

struct EqualizerView: View {
    let active: Bool
    @Environment(\.albumPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        if reduceMotion {
            // Still bars: shows playing vs paused without constant movement.
            HStack(alignment: .bottom, spacing: 2) {
                ForEach([0.5, 0.9, 0.65, 0.8], id: \.self) { h in
                    GeometryReader { g in
                        Capsule().fill(palette.accent)
                            .frame(height: active ? g.size.height * h : 3)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
            }
        } else {
            animatedBars
        }
    }

    private var animatedBars: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !active)) { ctx in
            GeometryReader { geo in
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(0..<4) { i in
                        let t = ctx.date.timeIntervalSinceReferenceDate
                        let d = Double(i)
                        // Two out-of-phase waves per bar read as music rather than a metronome.
                        let wave = 0.5 + 0.3 * sin(t * (5.1 + d * 1.7) + d * 1.3)
                                       + 0.2 * sin(t * (8.3 - d * 0.9) + d * 2.1)
                        Capsule().fill(palette.accent)
                            .frame(height: active ? max(3, geo.size.height * min(1, max(0.15, wave))) : 3)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: active)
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


/// Buttons dip slightly when pressed.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.84 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            // Instant press, quick snappy release.
            .animation(configuration.isPressed ? .linear(duration: 0.05)
                                               : .spring(response: 0.18, dampingFraction: 0.65),
                       value: configuration.isPressed)
    }
}

/// Fade + slight scale + blur, used for content appearing inside the island.
struct SoftReveal: ViewModifier {
    var progress: Double
    func body(content: Content) -> some View {
        content
            .opacity(progress)
            .scaleEffect(0.94 + 0.06 * progress, anchor: .top)
            .blur(radius: (1 - progress) * 6)
    }
}

extension AnyTransition {
    /// New track text rises in while the old one drifts up and away.
    static var trackChange: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: TrackSlide(offset: 10, progress: 0), identity: TrackSlide(offset: 10, progress: 1)),
            removal: .modifier(active: TrackSlide(offset: -10, progress: 0), identity: TrackSlide(offset: -10, progress: 1)))
    }
}

struct TrackSlide: ViewModifier {
    var offset: CGFloat
    var progress: Double
    func body(content: Content) -> some View {
        content
            .opacity(progress)
            .offset(y: offset * (1 - progress))
            .blur(radius: (1 - progress) * 3)
    }
}
