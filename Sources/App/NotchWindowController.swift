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
    /// Brief feedback for trackpad gestures, shown in the notch's right wing.
    @Published var hud: GestureHUD?
}

enum GestureHUD: Equatable {
    case volume(Int)
    case next
    case previous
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
    private let player: PlayerModel

    // Gesture tracking for one trackpad swipe.
    private var swipe = CGSize.zero
    private var swipeFired = false
    private var volumeStart = 0
    private var hudWork: DispatchWorkItem?

    init(player: PlayerModel) {
        self.player = player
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
        // Scroll events only reach us while the cursor is over the island (it's click-through elsewhere).
        if let s = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel], handler: { [weak self] e in
            MainActor.assumeIsolated { self?.handleScroll(e) }
            return e
        }) {
            monitors.append(s)
        }
    }

    // MARK: Gestures

    /// Two-finger swipe left/right skips tracks; up/down changes Spotify's volume.
    /// A mouse wheel changes volume in steps.
    private func handleScroll(_ e: NSEvent) {
        guard UserDefaults.standard.object(forKey: "notchGestures") as? Bool ?? true else { return }
        // Ignore momentum after the fingers lift, so one flick = one skip.
        guard e.momentumPhase.isEmpty else { return }

        guard e.hasPreciseScrollingDeltas else {
            // Classic mouse wheel: 5% per notch.
            let step = e.scrollingDeltaY > 0 ? 5 : (e.scrollingDeltaY < 0 ? -5 : 0)
            guard step != 0 else { return }
            let v = max(0, min(100, player.nowPlaying.volume + step))
            player.setVolume(v)
            flash(.volume(v))
            return
        }

        if e.phase == .began || e.phase == .mayBegin {
            swipe = .zero
            swipeFired = false
            volumeStart = player.nowPlaying.volume
        }
        // Normalise to the direction the fingers actually moved, whatever the scroll setting.
        let natural = e.isDirectionInvertedFromDevice
        let fingerRight = natural ? e.scrollingDeltaX : -e.scrollingDeltaX
        let fingerUp = natural ? -e.scrollingDeltaY : e.scrollingDeltaY
        swipe.width += fingerRight
        swipe.height += fingerUp

        let horizontal = abs(swipe.width) > abs(swipe.height) * 1.4
        if horizontal {
            if !swipeFired && abs(swipe.width) > 70 {
                swipeFired = true
                if swipe.width < 0 { player.next(); flash(.next) } else { player.previous(); flash(.previous) }
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            }
        } else if abs(swipe.height) > 6 && !swipeFired {
            // About 2.5 points of finger travel per 1% of volume.
            let v = max(0, min(100, volumeStart + Int(swipe.height / 2.5)))
            if v != player.nowPlaying.volume {
                player.setVolume(v)
                if v == 0 || v == 100 {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
            }
            flash(.volume(v))
        }
    }

    private func flash(_ hud: GestureHUD) {
        if state.hud != hud {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { state.hud = hud }
        }
        hudWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.easeOut(duration: 0.25)) { self?.state.hud = nil }
        }
        hudWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1, execute: work)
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
