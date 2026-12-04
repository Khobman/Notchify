import SwiftUI

struct MenuBarView: View {
    @ObservedObject var player: PlayerModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ArtworkView(image: player.artwork, size: 48, radius: 8)
                VStack(alignment: .leading) {
                    Text(player.nowPlaying.title.isEmpty ? "Spotify isn't playing" : player.nowPlaying.title)
                        .font(.headline).lineLimit(1)
                    Text(player.nowPlaying.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            ProgressScrubber(player: player)
            ControlsRow(player: player).frame(maxWidth: .infinity)
            HStack {
                Image(systemName: "speaker.fill")
                Slider(value: Binding(
                    get: { Double(player.nowPlaying.volume) },
                    set: { player.setVolume(Int($0)) }
                ), in: 0...100)
                Image(systemName: "speaker.wave.3.fill")
            }
            Divider()
            HStack {
                SettingsLink { Text("Settings…") }
                    // Menu bar apps must activate first or the window opens behind others.
                    .simultaneousGesture(TapGesture().onEnded { NSApp.activate(ignoringOtherApps: true) })
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(16)
        .frame(width: 300)
        .background(Color.black.opacity(0.001))
    }
}

struct SettingsView: View {
    @AppStorage("expandOnHover") private var expandOnHover = true
    @AppStorage("showOnExternalDisplays") private var showOnExternal = false
    @AppStorage("lockScreenPlayer") private var lockScreenPlayer = true
    @AppStorage("lockScreenPlayerOnlyWhenPlaying") private var lockOnlyWhenPlaying = true
    var body: some View {
        Form {
            Toggle("Expand notch on hover", isOn: $expandOnHover)
            Toggle("Show pill on external displays", isOn: $showOnExternal)
            Section("Lock screen (experimental)") {
                Toggle("Show player on the lock screen", isOn: $lockScreenPlayer)
                Toggle("Only when Spotify has a track loaded", isOn: $lockOnlyWhenPlaying)
                    .disabled(!lockScreenPlayer)
            }
        }
        .padding(20)
        .frame(width: 360)
    }
}
