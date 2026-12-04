import SwiftUI

/// Glassy now-playing card drawn over the lock screen.
struct LockScreenPlayerView: View {
    @ObservedObject var player: PlayerModel

    var body: some View {
        let np = player.nowPlaying
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                ArtworkView(image: player.artwork, size: 64, radius: 12)
                VStack(alignment: .leading, spacing: 3) {
                    Text(np.title).font(.headline).lineLimit(1)
                    Text(np.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                EqualizerView(active: np.isPlaying).frame(width: 22, height: 20)
            }
            ProgressScrubber(player: player)
            ControlsRow(player: player)
        }
        .foregroundStyle(.white)
        .padding(18)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .environment(\.colorScheme, .dark)
        .padding(4)
    }
}
