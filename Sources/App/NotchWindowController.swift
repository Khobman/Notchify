import SwiftUI

/// Hover state for the notch, driven by the window controller's mouse tracking
/// (SwiftUI's onHover can't fire while the panel ignores mouse events).
@MainActor
final class NotchState: ObservableObject {
    @Published var expanded = false
    /// Size of the visible black shape right now, in points, top-centre anchored.
    var hitSize: CGSize = .zero
    /// Lets the view ask the controller to open (click to expand), so timers stay in sync.
    var requestExpand: (() -> Void)?
}

/// A borderless panel pinned over the MacBook notch. It is click-through everywhere
/// except the black shape, so it never blocks the menu bar or window title bars.
/// On Macs without a notch it sits at the top centre as a floating pill.
@MainActor
final class NotchWindowController {
    static let expandedSize = CGSize(width: 540, height: 204)

    private let panel: NSPanel
    private let state = NotchState()
    private var monitors: [Any] = []
    private var collapseWork: DispatchWorkItem?
    /// Polls the cursor while expanded, so a missed mouse event can never leave the notch stuck open.
    private var watchdog: Timer?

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
        panel.ignoresMouseEvents = true
        panel.contentView = NSHostingView(rootView: NotchView(player: player, state: state, notch: Self.notchSize()))
        state.requestExpand = { [weak self] in self?.setExpanded(true) }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in Task { @MainActor in self?.position() } }

        // Global monitor sees moves over other apps; local monitor sees moves over our own panel.
        let handler: (NSEvent) -> Void = { [weak self] _ in
            Task { @MainActor in self?.mouseMoved() }
        }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: handler) {
            monitors.append(g)
        }
        // A click anywhere outside the island closes it straight away.
        if let c = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            Task { @MainActor in self?.clickedOutside() }
        }) {
            monitors.append(c)
        }
        if let l = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { e in
            handler(e); return e
        }) {
            monitors.append(l)
        }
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

    /// Expands when the cursor enters the black shape, collapses shortly after it leaves.
    private func mouseMoved() {
        let p = NSEvent.mouseLocation
        let f = panel.frame
        let hit = state.expanded ? Self.expandedSize : state.hitSize
        // Small slop so the thin notch is easy to hit.
        let rect = CGRect(x: f.midX - hit.width / 2 - 6, y: f.maxY - hit.height - 6,
                          width: hit.width + 12, height: hit.height + 6)
        let inside = rect.contains(p)
        panel.ignoresMouseEvents = !inside

        let wantsHover = UserDefaults.standard.object(forKey: "expandOnHover") as? Bool ?? true
        if inside {
            // Clear the pending close too, otherwise the next exit never schedules a new one
            // (this was the "notch stays open" bug).
            collapseWork?.cancel()
            collapseWork = nil
            if wantsHover && !state.expanded { setExpanded(true) }
        } else if state.expanded && collapseWork == nil {
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.collapseWork = nil
                self.setExpanded(false)
            }
            collapseWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
        }
    }

    private func clickedOutside() {
        guard state.expanded else { return }
        let p = NSEvent.mouseLocation
        let f = panel.frame
        let s = Self.expandedSize
        let rect = CGRect(x: f.midX - s.width / 2, y: f.maxY - s.height, width: s.width, height: s.height)
        if !rect.contains(p) {
            collapseWork?.cancel()
            collapseWork = nil
            setExpanded(false)
        }
    }

    private func setExpanded(_ value: Bool) {
        guard state.expanded != value else { return }
        withAnimation(value ? NotchMotion.open : NotchMotion.close) { state.expanded = value }
        if value {
            watchdog?.invalidate()
            let t = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.mouseMoved() }
            }
            RunLoop.main.add(t, forMode: .common)
            watchdog = t
        } else {
            watchdog?.invalidate()
            watchdog = nil
            panel.ignoresMouseEvents = true
            // Re-check: the cursor may still be over the collapsed notch.
            DispatchQueue.main.async { [weak self] in self?.mouseMoved() }
        }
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

/// Shared motion curves so every part of the island moves the same way.
enum NotchMotion {
    static let open = Animation.spring(response: 0.42, dampingFraction: 0.78, blendDuration: 0.1)
    static let close = Animation.spring(response: 0.34, dampingFraction: 0.92)
    static let content = Animation.spring(response: 0.36, dampingFraction: 0.86)
}

extension NSScreen {
    static var builtIn: NSScreen? {
        screens.first { $0.safeAreaInsets.top > 0 }
    }
}
