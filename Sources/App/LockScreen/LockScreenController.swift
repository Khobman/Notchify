import SwiftUI

/// Shows a Notchify player on top of the macOS lock screen while the Mac is locked,
/// and removes it the moment the user unlocks.
@MainActor
final class LockScreenController {
    private let player: PlayerModel
    private var window: NSPanel?
    private var observers: [NSObjectProtocol] = []

    private var enabled: Bool { UserDefaults.standard.object(forKey: "lockScreenPlayer") as? Bool ?? true }
    private var onlyWhenPlaying: Bool {
        UserDefaults.standard.object(forKey: "lockScreenPlayerOnlyWhenPlaying") as? Bool ?? true
    }

    init(player: PlayerModel) {
        self.player = player
    }

    func start() {
        let center = DistributedNotificationCenter.default()
        observers.append(center.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.screenLocked() }
        })
        observers.append(center.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.hide() }
        })
    }

    private func screenLocked() {
        guard enabled, SkyLightSpace.shared.isAvailable else { return }
        player.refresh()
        if onlyWhenPlaying && player.nowPlaying.state == .stopped { return }
        show()
    }

    private func show() {
        guard let screen = NSScreen.builtIn ?? NSScreen.main else { return }
        // View size plus the padding reserved for its glow.
        let size = CGSize(width: LockScreenPlayerView.size.width + LockScreenPlayerView.glowRoom * 2,
                          height: LockScreenPlayerView.size.height + LockScreenPlayerView.glowRoom * 2)
        // Lower third of the screen, clear of the clock and the password field.
        let frame = CGRect(x: screen.frame.midX - size.width / 2,
                           y: screen.frame.minY + screen.frame.height * 0.20,
                           width: size.width, height: size.height)

        let panel = window ?? makePanel()
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        SkyLightSpace.shared.adopt(panel)
        window = panel
    }

    /// Shows the card on the normal desktop (no private API), for checking the design.
    func preview() {
        guard let screen = NSScreen.main else { return }
        let size = CGSize(width: LockScreenPlayerView.size.width + LockScreenPlayerView.glowRoom * 2,
                          height: LockScreenPlayerView.size.height + LockScreenPlayerView.glowRoom * 2)
        let panel = makePanel()
        panel.level = .floating
        panel.setFrame(CGRect(x: screen.frame.midX - size.width / 2, y: screen.frame.midY - size.height / 2,
                              width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        window = panel
    }

    private func hide() {
        window?.orderOut(nil)
        // Recreate next time: a window that was adopted into the space stays there.
        window = nil
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero,
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        let host = NSHostingView(rootView: LockScreenPlayerView(player: player))
        // Fully transparent backing so only the rounded card is drawn, never a square behind it.
        host.wantsLayer = true
        host.layer?.backgroundColor = .clear
        host.layer?.isOpaque = false
        panel.contentView = host
        return panel
    }
}
