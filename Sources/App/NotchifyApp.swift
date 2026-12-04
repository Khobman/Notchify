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

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let player = PlayerModel()
    private var notch: NotchWindowController?
    private var lockScreen: LockScreenController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        player.start()
        notch = NotchWindowController(player: player)
        notch?.show()
        lockScreen = LockScreenController(player: player)
        lockScreen?.start()
        // Developer aid: `open Notchify.app --args -previewLockCard` shows the card as a normal window.
        if UserDefaults.standard.bool(forKey: "previewLockCard") { lockScreen?.preview() }
    }
}
