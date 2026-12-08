import SwiftUI
import WidgetKit
import ServiceManagement

struct MenuBarView: View {
    @ObservedObject var player: PlayerModel
    @AppStorage(ArtworkStyle.storageKey, store: SharedStore.defaults) private var style: ArtworkStyle = .vinyl

    @AppStorage("menuBarShowsLyrics") private var showLyrics = false
    @AppStorage("lyricsEnabled") private var lyricsEnabled = true

    private var np: NowPlaying { player.nowPlaying }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                if showLyrics && lyricsEnabled {
                    LyricsView(player: player, fontSize: 19)
                        .frame(height: 260)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                } else {
                    hero
                        // Click the artwork to bring Spotify forward.
                        .onTapGesture { openSpotify() }
                        .help("Open Spotify")
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }
            }
            .overlay(alignment: .topLeading) {
                if lyricsEnabled {
                    Button { withAnimation(.spring(response: 0.4, dampingFraction: 0.88)) { showLyrics.toggle() } } label: {
                        Image(systemName: showLyrics ? "photo" : "quote.bubble")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(.black.opacity(0.35)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressableStyle())
                    .help(showLyrics ? "Show artwork" : "Show lyrics")
                }
            }
            VStack(spacing: 3) {
                Text(np.title.isEmpty ? "Spotify isn't playing" : np.title)
                    .font(.system(size: 16, weight: .bold)).lineLimit(1)
                Text(np.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            .animation(.easeInOut(duration: 0.25), value: np.trackID)
            ProgressScrubber(player: player)
            ControlsRow(player: player).frame(maxWidth: .infinity)
            HStack(spacing: 8) {
                Image(systemName: "speaker.fill").font(.caption)
                Slider(value: Binding(
                    get: { Double(player.nowPlaying.volume) },
                    set: { player.setVolume(Int($0)) }
                ), in: 0...100)
                .tint(player.palette.accent)
                Image(systemName: "speaker.wave.3.fill").font(.caption)
            }
            .foregroundStyle(.secondary)
            Divider().overlay(.white.opacity(0.15))
            HStack {
                SettingsLink { Text("Settings…") }
                    // Menu bar apps must activate first or the window opens behind others.
                    .simultaneousGesture(TapGesture().onEnded { NSApp.activate(ignoringOtherApps: true) })
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(.plain)
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(width: 320)
        .background(AmbientArtwork(image: player.artwork, palette: player.palette, blur: 45, dim: 0.5))
        .environment(\.colorScheme, .dark)
        .environment(\.albumPalette, player.palette)
        .animation(.easeInOut(duration: 0.45), value: player.palette)
    }

    /// Large artwork at the top of the popover.
    @ViewBuilder private var hero: some View {
        switch style {
        case .cover:
            ArtworkView(image: player.artwork, size: 284, radius: 16, style: .cover, trackID: np.trackID)
                .animation(.spring(response: 0.5, dampingFraction: 0.8), value: np.trackID)
        case .vinyl:
            ZStack(alignment: .topTrailing) {
                ArtworkView(image: player.artwork, size: 236, style: .vinyl,
                            isPlaying: np.isPlaying, trackID: np.trackID)
                    .frame(maxWidth: .infinity)
                Tonearm(onRecord: np.isPlaying, length: 150).offset(x: -6, y: -6)
            }
            .frame(height: 240)
        case .sleeve:
            ArtworkView(image: player.artwork, size: 190, radius: 6, style: .sleeve,
                        isPlaying: np.isPlaying, trackID: np.trackID)
                .frame(maxWidth: .infinity)
                .frame(height: 200)
        }
    }
}

private func openSpotify() {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") else { return }
    NSWorkspace.shared.openApplication(at: url, configuration: .init())
}

struct SettingsView: View {
    @AppStorage("expandOnHover") private var expandOnHover = true
    @AppStorage("lockScreenPlayer") private var lockScreenPlayer = true
    @AppStorage("lockScreenPlayerOnlyWhenPlaying") private var lockOnlyWhenPlaying = true
    @AppStorage("notchGestures") private var notchGestures = true
    @AppStorage("lyricsEnabled") private var lyricsEnabled = true
    @AppStorage("notchLyricLine") private var notchLyricLine = true
    @AppStorage(ArtworkStyle.storageKey, store: SharedStore.defaults) private var style: ArtworkStyle = .vinyl

    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginItemError: String?

    var body: some View {
        Form {
            Section("General") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
                if let loginItemError {
                    Text(loginItemError).font(.caption).foregroundStyle(.red)
                }
            }
            Section("Album art") {
                Picker("Style", selection: $style) {
                    ForEach(ArtworkStyle.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.radioGroup)
                .onChange(of: style) { _, _ in WidgetCenter.shared.reloadAllTimelines() }
            }
            Section("Notch") {
                Toggle("Expand notch on hover", isOn: $expandOnHover)
                Toggle("Trackpad gestures", isOn: $notchGestures)
                Toggle("Show the current lyric line", isOn: $notchLyricLine)
                    .disabled(!lyricsEnabled)
                Text("Swipe left or right on the notch to skip. Swipe up or down, or use a mouse wheel, to change volume.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Lock screen (experimental)") {
                Toggle("Show player on the lock screen", isOn: $lockScreenPlayer)
                Toggle("Only when Spotify has a track loaded", isOn: $lockOnlyWhenPlaying)
                    .disabled(!lockScreenPlayer)
                Toggle("Lyrics", isOn: $lyricsEnabled)
                    .disabled(!lockScreenPlayer)
                Text("Synced lyrics from LRCLIB, a free lyrics database. Song title and artist are sent to lrclib.net.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420, height: 600)
        .onAppear { launchAtLogin = SMAppService.mainApp.status == .enabled }
    }

    /// Registers or removes Notchify as a login item. Reverts the toggle if macOS refuses.
    private func setLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        guard enabled != (service.status == .enabled) else { return }
        do {
            if enabled { try service.register() } else { try service.unregister() }
            loginItemError = nil
        } catch {
            loginItemError = "Couldn't change login item: \(error.localizedDescription)"
            launchAtLogin = service.status == .enabled
        }
    }
}
