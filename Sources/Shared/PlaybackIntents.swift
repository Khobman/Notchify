import AppIntents
import Foundation

/// Interactive widget buttons (macOS 14+) run these intents inside the widget extension.
/// They hand the command to the Notchify app, which talks to Spotify and then
/// reloads the widget with the new state.
private func forward(_ command: SpotifyScript.Command) {
    DistributedNotificationCenter.default().postNotificationName(
        command.notificationName, object: nil, userInfo: nil, deliverImmediately: true)
}

struct PlayPauseIntent: AppIntent {
    static var title: LocalizedStringResource = "Play or Pause Spotify"
    func perform() async throws -> some IntentResult {
        forward(.playpause)
        return .result()
    }
}

struct NextTrackIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Track"
    func perform() async throws -> some IntentResult {
        forward(.next)
        return .result()
    }
}

struct PreviousTrackIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous Track"
    func perform() async throws -> some IntentResult {
        forward(.previous)
        return .result()
    }
}
