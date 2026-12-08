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
        let layout = Self.layout(on: screen)
        let panel = window ?? makePanel(lyricsHeight: layout.lyricsHeight)
        panel.setFrame(layout.frame, display: true)
        panel.orderFrontRegardless()
        SkyLightSpace.shared.adopt(panel)
        window = panel
    }

    /// Places the pill just under the lock screen clock, and sizes the lyrics drawer so it
    /// stops above the user picture and password field.
    private static func layout(on screen: NSScreen) -> (frame: CGRect, lyricsHeight: CGFloat) {
        let card = LockScreenPlayerView.size
        let glow = LockScreenPlayerView.glowRoom
        let s = screen.frame
        let cardTop = s.maxY - s.height * 0.31
        let lowestAllowed = s.minY + s.height * 0.22       // keep clear of the login controls
        let room = cardTop - card.height - lowestAllowed
        let lyricsHeight = max(150, min(300, room))
        let height = card.height + lyricsHeight + glow * 2
        let frame = CGRect(x: s.midX - card.width / 2 - glow, y: cardTop + glow - height,
                           width: card.width + glow * 2, height: height)
        return (frame, lyricsHeight)
    }

    /// Shows the card on the normal desktop (no private API), for checking the design.
    func preview() {
        guard let screen = NSScreen.main else { return }
        let layout = Self.layout(on: screen)
        let panel = makePanel(lyricsHeight: layout.lyricsHeight)
        panel.level = .floating
        panel.setFrame(layout.frame, display: true)
        panel.orderFrontRegardless()
        window = panel
    }

    private func hide() {
        window?.orderOut(nil)
        // Recreate next time: a window that was adopted into the space stays there.
        window = nil
    }

    private func makePanel(lyricsHeight: CGFloat) -> NSPanel {
        let panel = NSPanel(contentRect: .zero,
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        let host = NSHostingView(rootView: LockScreenPlayerView(player: player, lyricsHeight: lyricsHeight))
        // Fully transparent backing so only the rounded card is drawn, never a square behind it.
        host.wantsLayer = true
        host.layer?.backgroundColor = .clear
        host.layer?.isOpaque = false
        panel.contentView = host
        return panel
    }
}
