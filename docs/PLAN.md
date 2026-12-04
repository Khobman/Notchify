# Notchify: plan and architecture

Working name **Notchify** (rename any time). A native Swift/SwiftUI macOS app for Spotify.

## What macOS allows (honest limits)

- **Lock screen:** third-party apps cannot draw custom UI or add buttons on the macOS lock screen.
  What *does* appear there is the system Now Playing card, which Spotify's own app already feeds
  (title, art, play/pause, skip, scrub). Notchify can't replace or restyle it. We can make sure
  everything stays in sync and add "lock-screen-adjacent" features: media keys, a global hotkey HUD,
  and Control Center / desktop widgets that are visible as soon as you unlock.
- **Notch:** there is no public API for the notch. Apps like this place a borderless window over the
  menu bar at the notch position. That's what we do. It works well, but it is a window, not a system feature.
- **MediaRemote (private framework):** Apple blocked third-party access in macOS 15.4+. We avoid it
  entirely: because the app is Spotify-only, we use Spotify's **AppleScript** interface plus its
  `com.spotify.client.PlaybackStateChanged` broadcast. No private APIs, no login needed.
- **Widgets:** WidgetKit widgets on the desktop and in Notification Center (macOS 14+) support
  interactive buttons via App Intents. They refresh on a budget, so the progress bar is approximate.
- **App Store:** the Apple Events exception entitlement makes App Store approval uncertain.
  Plan is direct distribution (signed + notarized DMG).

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
