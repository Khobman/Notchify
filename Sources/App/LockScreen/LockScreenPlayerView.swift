import SwiftUI

/// Now-playing card drawn over the lock screen: artwork-tinted glass, big art,
/// live scrubber and controls, with a soft entrance when the Mac locks.
struct LockScreenPlayerView: View {
    @ObservedObject var player: PlayerModel
    @AppStorage(ArtworkStyle.storageKey, store: SharedStore.defaults) private var style: ArtworkStyle = .vinyl
    @State private var appeared = false
    @State private var playHover = false
    @State private var playTaps = 0

    static let size = CGSize(width: 640, height: 236)
    private static let radius: CGFloat = 46
    private var np: NowPlaying { player.nowPlaying }

    var body: some View {
        HStack(spacing: 26) {
            artwork
                .shadow(color: .black.opacity(0.45), radius: 18, y: 10)
            VStack(alignment: .leading, spacing: 0) {
                header
                ZStack(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(np.title.isEmpty ? "Not playing" : np.title)
                            .font(.system(size: 23, weight: .bold, design: .rounded))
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
                Spacer(minLength: 12)
                ProgressScrubber(player: player)
                controls.padding(.top, 12)
            }
            .frame(maxHeight: .infinity)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 26)
        .padding(.vertical, 24)
        .frame(width: Self.size.width, height: Self.size.height)
        .background { glass }
        .contentShape(RoundedRectangle(cornerRadius: Self.radius, style: .continuous))
        .environment(\.colorScheme, .dark)
        .environment(\.albumPalette, player.palette)
        .animation(.easeInOut(duration: 0.6), value: player.palette)
        // Entrance: rise, sharpen and fade in once the lock screen appears.
        .scaleEffect(appeared ? 1 : 0.94)
        .offset(y: appeared ? 0 : 18)
        .blur(radius: appeared ? 0 : 10)
        .opacity(appeared ? 1 : 0)
        .padding(40)    // room for the glow inside the window
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.82).delay(0.15)) { appeared = true }
        }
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
            Button {
                playTaps += 1
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                player.playPause()
            } label: {
                ZStack {
                    Circle().fill(.white)
                        .shadow(color: player.palette.accent.opacity(playHover ? 0.85 : 0.55),
                                radius: playHover ? 22 : 14)
                    Image(systemName: np.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.black)
                        .offset(x: np.isPlaying ? 0 : 1.5)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: playTaps)
                }
                .frame(width: 50, height: 50)
                .scaleEffect(playHover ? 1.08 : 1)
                .contentShape(Circle())
            }
            .buttonStyle(PressableStyle())
            .onHover { h in withAnimation(.spring(response: 0.25, dampingFraction: 0.65)) { playHover = h } }
            Spacer()
            IconButton("forward.fill", size: 19, action: player.next)
            Spacer()
            IconButton("repeat", size: 14, active: np.repeating, action: player.toggleRepeat)
        }
        .padding(.horizontal, 6)
    }

    /// Layered glass: blurred artwork, a colour wash, frosted material, and a lit edge.
    private var glass: some View {
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
        return ZStack {
            AmbientArtwork(image: player.artwork, palette: player.palette, blur: 70, dim: 0.25)
            LinearGradient(colors: [player.palette.accent.opacity(0.28), .black.opacity(0.45)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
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
        .shadow(color: player.palette.accent.opacity(0.35), radius: 36, y: 12)
        .shadow(color: .black.opacity(0.35), radius: 20, y: 14)
    }

    @ViewBuilder private var artwork: some View {
        let side: CGFloat = 188
        switch style {
        case .cover:
            ArtworkView(image: player.artwork, size: side, radius: 24, style: .cover, trackID: np.trackID)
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
