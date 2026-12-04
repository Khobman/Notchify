import AppKit

/// Puts windows into a private window-server "space" that sits above the lock screen.
///
/// macOS has no public API for this. We use the private SkyLight framework, the same
/// technique used by lock-screen apps such as MediaMate and WidgetScreen, and by
/// Lakr233/SkyLightWindow (MIT), which this is adapted from.
///
/// Everything is resolved with dlsym, so if Apple removes a symbol the feature
/// switches itself off instead of crashing. Not App Store safe.
final class SkyLightSpace {
    static let shared = SkyLightSpace()

    /// Absolute space levels known from the window server.
    /// 300 = screen lock, 400 = notification centre at screen lock (above the lock UI).
    private static let lockScreenLevel: Int32 = 400

    private typealias MainConnectionID = @convention(c) () -> Int32
    private typealias SpaceCreate = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias SpaceSetAbsoluteLevel = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias ShowSpaces = @convention(c) (Int32, CFArray) -> Int32
    private typealias SpaceAddWindows = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32

    private let connection: Int32
    private let space: Int32
    private let addWindows: SpaceAddWindows

    let isAvailable: Bool

    private init() {
        let path = "/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight"
        guard let handle = dlopen(path, RTLD_NOW),
              let mainSym = dlsym(handle, "SLSMainConnectionID"),
              let createSym = dlsym(handle, "SLSSpaceCreate"),
              let levelSym = dlsym(handle, "SLSSpaceSetAbsoluteLevel"),
              let showSym = dlsym(handle, "SLSShowSpaces"),
              let addSym = dlsym(handle, "SLSSpaceAddWindowsAndRemoveFromSpaces")
        else {
            connection = 0; space = 0
            addWindows = { _, _, _, _ in -1 }
            isAvailable = false
            NSLog("Notchify: SkyLight symbols unavailable, lock screen player disabled")
            return
        }
        let main = unsafeBitCast(mainSym, to: MainConnectionID.self)
        let create = unsafeBitCast(createSym, to: SpaceCreate.self)
        let setLevel = unsafeBitCast(levelSym, to: SpaceSetAbsoluteLevel.self)
        let show = unsafeBitCast(showSym, to: ShowSpaces.self)
        addWindows = unsafeBitCast(addSym, to: SpaceAddWindows.self)

        connection = main()
        space = create(connection, 1, 0)
        _ = setLevel(connection, space, Self.lockScreenLevel)
        _ = show(connection, [space] as CFArray)
        isAvailable = space != 0
    }

    /// Moves the window into the lock-screen space. Call after the window has a windowNumber.
    func adopt(_ window: NSWindow) {
        guard isAvailable else { return }
        _ = addWindows(connection, space, [window.windowNumber] as CFArray, 7)
    }
}
