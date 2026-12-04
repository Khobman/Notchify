import SwiftUI

/// A borderless, click-through-when-idle panel pinned over the MacBook notch.
/// On Macs without a notch it sits at the top centre as a floating pill.
final class NotchWindowController {
    private let panel: NSPanel
    static let expandedSize = CGSize(width: 520, height: 190)

    init(player: PlayerModel) {
        panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar + 1          // above the menu bar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.isMovable = false
        panel.contentView = NSHostingView(rootView: NotchView(player: player, notch: Self.notchSize()))

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.position() }
    }

    func show() {
        position()
        panel.orderFrontRegardless()
    }

    private func position() {
        guard let screen = NSScreen.builtIn ?? NSScreen.main else { return }
        let size = Self.expandedSize
        let frame = screen.frame
        panel.setFrame(
            CGRect(x: frame.midX - size.width / 2, y: frame.maxY - size.height,
                   width: size.width, height: size.height),
            display: true
        )
    }

    /// Size of the physical notch, derived from the auxiliary top areas (macOS 12+).
    static func notchSize() -> CGSize {
        guard let screen = NSScreen.builtIn,
              let left = screen.auxiliaryTopLeftArea,
              let right = screen.auxiliaryTopRightArea else {
            return CGSize(width: 200, height: 32)   // fallback pill for non-notch displays
        }
        return CGSize(width: screen.frame.width - left.width - right.width,
                      height: screen.safeAreaInsets.top)
    }
}

extension NSScreen {
    static var builtIn: NSScreen? {
        screens.first { $0.safeAreaInsets.top > 0 }
    }
}
