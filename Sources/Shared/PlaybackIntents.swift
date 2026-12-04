import AppIntents
import WidgetKit

/// Interactive widget buttons (macOS 14+) run these intents.
struct PlayPauseIntent: AppIntent {
    static var title: LocalizedStringResource = "Play or Pause Spotify"
    func perform() async throws -> some IntentResult {
        SpotifyScript.send(.playpause)
        if let np = SpotifyScript.fetch() { SharedStore.save(np) }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct NextTrackIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Track"
    func perform() async throws -> some IntentResult {
        SpotifyScript.send(.next)
        return .result()
    }
}

struct PreviousTrackIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous Track"
    func perform() async throws -> some IntentResult {
        SpotifyScript.send(.previous)
        return .result()
    }
}
