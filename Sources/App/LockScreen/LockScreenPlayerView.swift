import SwiftUI

/// Now-playing card drawn over the lock screen: artwork-tinted glass, big art,
/// live scrubber and controls, with a soft entrance when the Mac locks.
struct LockScreenPlayerView: View {
    @ObservedObject var player: PlayerModel
    /// How far the lyrics drawer can open below the pill (the controller fits it above the password field).
    var lyricsHeight: CGFloat = 250
    @AppStorage(ArtworkStyle.storageKey, store: SharedStore.defaults) private var style: ArtworkStyle = .vinyl
    /// Remembered between locks, so lyrics stay open if you left them open.
    @AppStorage("lockScreenLyricsOpen") private var showLyrics = false
    @AppStorage("lyricsEnabled") private var lyricsEnabled = true
    @State private var appeared = false

    /// Wider than before so the round ends don't squeeze the text and controls.
    static let size = CGSize(width: 800, height: 224)
    /// Transparent margin around the card for its shadows.
    static let glowRoom: CGFloat = 80
    /// Fully rounded ends (a pill) when closed; a softer rounded card when the lyrics are open.
    private var radius: CGFloat { lyricsOpen ? 56 : Self.size.height / 2 }
    private var lyricsOpen: Bool { showLyrics && lyricsEnabled }
    private var np: NowPlaying { player.nowPlaying }

    var body: some View {
        VStack(spacing: 0) {
            pill
            if lyricsOpen {
                LyricsView(player: player, fontSize: 24)
                    .padding(.horizontal, 64)
                    .padding(.bottom, 26)
                    .frame(width: Self.size.width, height: lyricsHeight)
                    // The drawer slides down out of the pill.
                    .transition(.asymmetric(
                        insertion: .move(edge: .top).combined(with: .opacity),
                        removal: .move(edge: .top).combined(with: .opacity)))
            }
        }
        .frame(width: Self.size.width)
        .background { glass }
        .overlay(alignment: .bottom) { drawerHandle }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .environment(\.colorScheme, .dark)
        .environment(\.albumPalette, player.palette)
        .animation(.easeInOut(duration: 0.6), value: player.palette)
        .animation(.spring(response: 0.55, dampingFraction: 0.86), value: lyricsOpen)
        // Entrance: rise, sharpen and fade in once the lock screen appears.
        .scaleEffect(appeared ? 1 : 0.94, anchor: .top)
        .offset(y: appeared ? 0 : 18)
        .blur(radius: appeared ? 0 : 10)
        .opacity(appeared ? 1 : 0)
        .shadow(color: player.palette.accent.opacity(0.3), radius: 26, y: 10)
        .shadow(color: .black.opacity(0.3), radius: 16, y: 10)
        .padding(Self.glowRoom)    // room for the glow so it never hits the window's square edge
        .frame(maxHeight: .infinity, alignment: .top)
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.82).delay(0.15)) { appeared = true }
        }
    }

    /// Small grabber on the bottom edge: click to pull the lyrics drawer open or push it closed.
    @ViewBuilder private var drawerHandle: some View {
        if lyricsEnabled {
            Button { showLyrics.toggle() } label: {
                HStack(spacing: 5) {
                    Image(systemName: lyricsOpen ? "chevron.compact.up" : "quote.bubble.fill")
                        .font(.system(size: lyricsOpen ? 16 : 10, weight: .bold))
                    if !lyricsOpen {
                        Text("Lyrics").font(.system(size: 10.5, weight: .semibold))
                    }
                }
                .foregroundStyle(.white.opacity(0.75))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(.white.opacity(lyricsOpen ? 0 : 0.12)))
                .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
            .padding(.bottom, lyricsOpen ? 6 : 9)
        }
    }

    private var pill: some View {
        HStack(spacing: 30) {
            artwork
                .shadow(color: .black.opacity(0.45), radius: 18, y: 10)
            VStack(alignment: .leading, spacing: 0) {
                header
                ZStack(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(np.title.isEmpty ? "Not playing" : np.title)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .lineLimit(1)
                        Text(np.artist)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                    }
                    .id(np.trackID)
                    .transition(.trackChange)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(NotchMotion.content, value: np.trackID)
                .padding(.top, 8)
                Spacer(minLength: 10)
                ProgressScrubber(player: player)
                controls.padding(.top, 10)
            }
            .frame(maxHeight: .infinity)
        }
        .foregroundStyle(.white)
        // Extra side padding keeps the art and controls clear of the round ends.
        .padding(.leading, 44)
        .padding(.trailing, 66)
        .padding(.top, 22)
        .padding(.bottom, 30)     // room for the lyrics handle
        .frame(width: Self.size.width, height: Self.size.height)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "waveform")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(player.palette.accent)
                .symbolEffect(.variableColor.iterative, isActive: np.isPlaying)
            Text(np.isPlaying ? "NOW PLAYING" : "PAUSED")
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(.white.opacity(0.6))
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.25), value: np.isPlaying)
            Spacer()
            if !np.album.isEmpty {
                Text(np.album)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                    .frame(maxWidth: 200, alignment: .trailing)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            IconButton("shuffle", size: 14, active: np.shuffling, action: player.toggleShuffle)
            Spacer()
            IconButton("backward.fill", size: 19, action: player.previous)
            Spacer()
            PlayButton(isPlaying: np.isPlaying, glow: player.palette.accent, action: player.playPause)
            Spacer()
            IconButton("forward.fill", size: 19, action: player.next)
            Spacer()
            IconButton("repeat", size: 14, active: np.repeating, action: player.toggleRepeat)
        }
        .padding(.horizontal, 6)
    }

    /// Layered glass: blurred artwork, a colour wash, and a lit edge.
    private var glass: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return ZStack {
            AmbientArtwork(image: player.artwork, palette: player.palette, blur: 70, dim: 0.25)
            LinearGradient(colors: [player.palette.accent.opacity(0.28), .black.opacity(0.45)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            // Darker under the lyrics so the text stays readable on bright covers.
            LinearGradient(colors: [.clear, .black.opacity(lyricsOpen ? 0.35 : 0)],
                           startPoint: .top, endPoint: .bottom)
            Color.black.opacity(0.18)
        }
        .clipShape(shape)
        .compositingGroup()
        .overlay(
            shape.strokeBorder(
                LinearGradient(colors: [.white.opacity(0.38), .white.opacity(0.06), .white.opacity(0.18)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 1)
        )
    }

    @ViewBuilder private var artwork: some View {
        let side: CGFloat = 168
        switch style {
        case .cover:
            // Rounder corners so the square cover sits naturally inside the pill's curve.
            ArtworkView(image: player.artwork, size: side, radius: 44, style: .cover, trackID: np.trackID)
                .animation(.spring(response: 0.5, dampingFraction: 0.8), value: np.trackID)
        case .vinyl:
            ZStack(alignment: .topTrailing) {
                ArtworkView(image: player.artwork, size: side, style: .vinyl,
                            isPlaying: np.isPlaying, trackID: np.trackID)
                Tonearm(onRecord: np.isPlaying, length: side * 0.62)
                    .offset(x: side * 0.1, y: -side * 0.04)
            }
            .frame(width: side + side * 0.1, height: side, alignment: .leading)
        case .sleeve:
            ArtworkView(image: player.artwork, size: side * 0.88, radius: 6, style: .sleeve,
                        isPlaying: np.isPlaying, trackID: np.trackID)
        }
    }
}

/// Big round play button. Its own view so hover changes don't re-render the whole card
/// (the blurred artwork background is expensive and was the source of the lag).
struct PlayButton: View {
    let isPlaying: Bool
    let glow: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            action()
        } label: {
            ZStack {
                Circle().fill(.white)
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.black)
                    .offset(x: isPlaying ? 0 : 1.5)
                    .contentTransition(.symbolEffect(.replace.downUp))
            }
            .frame(width: 50, height: 50)
            // Fixed shadow radius; only opacity changes, which is cheap to animate.
            .background(Circle().fill(glow).blur(radius: 12).opacity(hovering ? 0.9 : 0.5))
            .scaleEffect(hovering ? 1.06 : 1)
            .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .onHover { h in withAnimation(.easeOut(duration: 0.1)) { hovering = h } }
    }
}

/// Turntable arm that swings onto the record while playing and lifts off when paused.
struct Tonearm: View {
    let onRecord: Bool
    let length: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            // Arm
            Capsule()
                .fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.55)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: length * 0.045, height: length)
                .offset(y: length * 0.06)
            // Headshell
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(white: 0.75))
                .frame(width: length * 0.11, height: length * 0.16)
                .offset(y: length * 0.98)
            // Pivot
            Circle()
                .fill(RadialGradient(colors: [Color(white: 0.9), Color(white: 0.4)],
                                     center: .topLeading, startRadius: 0, endRadius: length * 0.12))
                .frame(width: length * 0.17, height: length * 0.17)
        }
        .frame(width: length * 0.2, height: length * 1.2, alignment: .top)
        .rotationEffect(.degrees(onRecord ? 24 : 4), anchor: UnitPoint(x: 0.5, y: 0.07))
        .shadow(color: .black.opacity(0.5), radius: 4, x: 2, y: 3)
        .animation(.spring(response: 0.9, dampingFraction: 0.75), value: onRecord)
    }
}
