import SwiftUI

/// Now-playing card drawn over the lock screen. Big artwork, album-coloured glass,
/// and a turntable tonearm in the vinyl styles.
struct LockScreenPlayerView: View {
    @ObservedObject var player: PlayerModel
    @AppStorage(ArtworkStyle.storageKey, store: SharedStore.defaults) private var style: ArtworkStyle = .vinyl

    static let size = CGSize(width: 560, height: 230)
    private var np: NowPlaying { player.nowPlaying }

    var body: some View {
        HStack(spacing: 22) {
            artwork
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(np.title).font(.system(size: 20, weight: .bold)).lineLimit(2)
                        Text(np.artist).font(.system(size: 15, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
                        Text(np.album).font(.system(size: 12)).foregroundStyle(.tertiary).lineLimit(1)
                    }
                    .animation(.easeInOut(duration: 0.3), value: np.trackID)
                    Spacer(minLength: 8)
                    EqualizerView(active: np.isPlaying).frame(width: 24, height: 22)
                }
                Spacer(minLength: 10)
                ProgressScrubber(player: player)
                ControlsRow(player: player).frame(maxWidth: .infinity).padding(.top, 10)
            }
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(width: Self.size.width, height: Self.size.height)
        .background {
            ZStack {
                AmbientArtwork(image: player.artwork, palette: player.palette, blur: 60, dim: 0.35)
                Rectangle().fill(.ultraThinMaterial).opacity(0.55)
            }
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 0.8))
        .shadow(color: player.palette.accent.opacity(0.35), radius: 40, y: 10)
        .environment(\.colorScheme, .dark)
        .environment(\.albumPalette, player.palette)
        .animation(.easeInOut(duration: 0.45), value: player.palette)
        .padding(30)    // room for the glow inside the window
    }

    @ViewBuilder private var artwork: some View {
        let side: CGFloat = 176
        switch style {
        case .cover:
            ArtworkView(image: player.artwork, size: side, radius: 18, style: .cover, trackID: np.trackID)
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
            ArtworkView(image: player.artwork, size: side * 0.86, radius: 6, style: .sleeve,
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
