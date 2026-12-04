# Notchify: plan and architecture

Working name **Notchify** (rename any time). A native Swift/SwiftUI macOS app for Spotify.

## What macOS allows (honest limits)

- **Lock screen:** Apple offers no public way to add UI to the macOS lock screen. Notchify uses a
  workaround (see "Lock screen player" below). The system Now Playing card that Spotify already
  feeds stays as it is.
- **Notch:** there is no public API for the notch. Apps like this place a borderless window over the
  menu bar at the notch position. That's what we do. It works well, but it is a window, not a system feature.
- **MediaRemote (private framework):** Apple blocked third-party access in macOS 15.4+. We avoid it
  entirely: because the app is Spotify-only, we use Spotify's **AppleScript** interface plus its
  `com.spotify.client.PlaybackStateChanged` broadcast. No private APIs, no login needed.
- **Widgets:** WidgetKit widgets on the desktop and in Notification Center (macOS 14+) support
  interactive buttons via App Intents. They refresh on a budget, so the progress bar is approximate.
- **App Store:** the Apple Events exception entitlement makes App Store approval uncertain.
  Plan is direct distribution (signed + notarized DMG).

## Lock screen player (experimental)

When the Mac locks (`com.apple.screenIsLocked`), Notchify shows a glassy now-playing card with art,
scrubber and controls on top of the lock screen, and removes it on unlock. It works by placing the
window in a private window-server space at the "notification centre at screen lock" level, using the
private SkyLight framework (`SLSSpaceCreate`, `SLSSpaceSetAbsoluteLevel`, `SLSShowSpaces`,
`SLSSpaceAddWindowsAndRemoveFromSpaces`). The same technique is used by MediaMate, WidgetScreen and
Lakr233/SkyLightWindow (MIT, which this code is adapted from).

Trade-offs:
- Private API: Apple can break it in any macOS update. Symbols are looked up at runtime, so the
  feature switches itself off instead of crashing. Not allowed on the Mac App Store.
- Untested here: whether the buttons accept clicks while locked needs checking on a real Mac.
  If they don't, the card still shows info, and media keys keep working.
- Can be turned off in Settings.

Other lock-screen ideas, not built yet:
- Take over the system Now Playing card (play silent audio to become the "now playing" app, then
  publish Spotify's info through `MPNowPlayingInfoCenter`). That would let us add like/shuffle
  commands, but it fights Spotify for the card, so it's risky.
- More cards on the lock screen: up next, lyrics, Spotify Connect device.

## Architecture

```
Spotify.app ──AppleScript──▶ SpotifyScript ◀── App Intents (widget buttons)
     │                            │
     └─ PlaybackStateChanged ─▶ PlayerModel ──▶ NotchView (overlay panel)
                                  │         └─▶ MenuBarView (menu bar popover)
                                  └─ SharedStore (App Group) ─▶ WidgetKit widget
```

- `Sources/Shared`: `NowPlaying` model, `SpotifyScript` (AppleScript bridge), App Group store, App Intents.
- `Sources/App`: menu bar app (no Dock icon), `PlayerModel`, notch `NSPanel`, SwiftUI views.
- `Sources/Widget`: WidgetKit extension (small + medium).
- Optional later: **Spotify Web API** (OAuth PKCE) for things AppleScript can't do: like/unlike,
  queue, lyrics-adjacent data, playlists, devices/Connect.

## Roadmap

**v0.1 (scaffolded now)**
- Lock screen player card (experimental, private API)
- Notch overlay: compact art + live equaliser around the notch, hover to expand into full player
  (art, title, scrubber, shuffle/prev/play/next/repeat)
- Floating pill fallback on Macs without a notch
- Menu bar player with volume
- Desktop widget (small/medium) with interactive controls

**v0.2**
- Track-change "peek" animation in the notch (like Dynamic Island)
- Colours sampled from album art
- Global hotkeys + on-screen HUD
- Launch at login, onboarding for Automation permission

**v0.3 (needs Spotify Web API login)**
- Like/save track, add to playlist, view queue, switch Spotify Connect device
- Large widget with up-next list

**Later ideas**
- Swipe gestures on the notch (two-finger swipe to skip), drag-and-drop shelf, lyrics, multi-display.

## Building

Requires Xcode 15+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```
brew install xcodegen
xcodegen generate
open Notchify.xcodeproj
```

Set your Team in Signing for both targets. First run asks for permission to control Spotify
(System Settings › Privacy & Security › Automation).
