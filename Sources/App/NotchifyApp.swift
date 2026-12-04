import SwiftUI

@main
struct NotchifyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("Notchify", systemImage: "music.note") {
            MenuBarView(player: delegate.player)
        }
        .menuBarExtraStyle(.window)

        Settings { SettingsView() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let player = PlayerModel()
    private var notch: NotchWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        player.start()
        notch = NotchWindowController(player: player)
        notch?.show()
    }
}
