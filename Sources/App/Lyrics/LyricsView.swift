import SwiftUI

/// Apple Music-style synced lyrics: the current line is large and bright, the rest fade
/// out, and the list glides so the current line sits in the upper third. Tap a line to jump to it.
struct LyricsView: View {
    @ObservedObject var player: PlayerModel
    var fontSize: CGFloat = 22

    var body: some View {
        Group {
            switch player.lyrics {
            case .synced(let lines):
                TimelineView(.periodic(from: .now, by: 0.2)) { ctx in
                    SyncedLyricsList(
                        lines: lines,
                        current: player.lyrics.currentIndex(at: player.nowPlaying.livePosition(at: ctx.date)),
                        fontSize: fontSize,
                        onTap: { player.seek(toSeconds: $0.time) })
                }
            case .plain(let lines):
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("These lyrics aren't synced to the song")
                            .font(.system(size: 11, weight: .semibold)).tracking(0.8)
                            .foregroundStyle(.white.opacity(0.45))
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            Text(line.isEmpty ? " " : line)
                                .font(.system(size: fontSize * 0.8, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 16)
                }
                .mask(Self.edgeFade)
            case .loading:
                message(icon: nil, "Finding lyrics…")
            case .instrumental:
                message(icon: "music.note", "Instrumental")
            case .notFound:
                message(icon: "text.badge.xmark", "No lyrics found for this song")
            case .unavailable:
                message(icon: "wifi.slash", "Lyrics need an internet connection")
            case .advert:
                message(icon: "megaphone", "Lyrics will be back after the ad")
            case .idle:
                message(icon: "quote.bubble", "Lyrics will show here")
            }
        }
        .transition(.opacity)
    }

    private func message(icon: String?, _ text: String) -> some View {
        VStack(spacing: 10) {
            if let icon {
                Image(systemName: icon).font(.system(size: 22, weight: .semibold))
            } else {
                ProgressView().controlSize(.small).tint(.white)
            }
            Text(text).font(.system(size: 14, weight: .medium))
        }
        .foregroundStyle(.white.opacity(0.6))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Soft fade at the top and bottom edges instead of a hard cut.
    static let edgeFade = LinearGradient(
        stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14),
                .init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
        startPoint: .top, endPoint: .bottom)
}

private struct SyncedLyricsList: View {
    let lines: [LyricLine]
    let current: Int?
    let fontSize: CGFloat
    let onTap: (LyricLine) -> Void
    @Environment(\.albumPalette) private var palette

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: fontSize * 0.65) {
                    // Spacer lines so the first and last lyric can reach the focus point.
                    Color.clear.frame(height: 30)
                    ForEach(lines) { line in
                        LyricRow(line: line, state: state(of: line), fontSize: fontSize, accent: palette.accent)
                            .id(line.id)
                            .onTapGesture { onTap(line) }
                    }
                    Color.clear.frame(height: 120)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .mask(LyricsView.edgeFade)
            .onAppear { scroll(proxy, animated: false) }
            .onChange(of: current) { _, _ in scroll(proxy, animated: true) }
        }
    }

    private func state(of line: LyricLine) -> LyricRow.State {
        guard let current else { return .upcoming }
        if line.id == current { return .current }
        return line.id < current ? .past : .upcoming
    }

    private func scroll(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let current else { return }
        let target = lines[max(0, current)].id
        if animated {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.9)) {
                proxy.scrollTo(target, anchor: UnitPoint(x: 0.5, y: 0.3))
            }
        } else {
            proxy.scrollTo(target, anchor: UnitPoint(x: 0.5, y: 0.3))
        }
    }
}

private struct LyricRow: View {
    enum State { case past, current, upcoming }
    let line: LyricLine
    let state: State
    let fontSize: CGFloat
    let accent: Color
    @SwiftUI.State private var hovering = false

    var body: some View {
        Group {
            if line.text.isEmpty {
                // Instrumental break: three dots that pulse on the current line.
                Image(systemName: "ellipsis")
                    .font(.system(size: fontSize * 0.9, weight: .bold))
                    .symbolEffect(.variableColor.iterative, isActive: state == .current)
            } else {
                Text(line.text)
                    .font(.system(size: fontSize, weight: .bold, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(.white)
        .opacity(opacity)
        .shadow(color: state == .current ? accent.opacity(0.7) : .clear, radius: 12)
        .blur(radius: state == .current || hovering ? 0 : 0.6)
        .scaleEffect(state == .current ? 1.0 : 0.94, anchor: .leading)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: state)
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
    }

    private var opacity: Double {
        if hovering && state != .current { return 0.75 }
        switch state {
        case .current: return 1
        case .upcoming: return 0.42
        case .past: return 0.22
        }
    }
}

/// One line of lyrics for tight spaces (the expanded notch). Shows the line being sung,
/// crossfading as it changes, and falls back to `fallback` (the album name) otherwise.
struct CurrentLyricLine: View {
    @ObservedObject var player: PlayerModel
    let fallback: String
    @AppStorage("notchLyricLine") private var enabled = true
    @Environment(\.albumPalette) private var palette

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            let line = currentText(at: ctx.date)
            HStack(spacing: 5) {
                if line != nil {
                    Image(systemName: "quote.opening")
                        .font(.system(size: 8, weight: .black))
                        .foregroundStyle(palette.accent)
                }
                Text(line ?? fallback)
                    .font(line == nil ? .caption : .system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(line == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.white.opacity(0.9)))
                    .lineLimit(1)
                    .id(line ?? fallback)
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                            removal: .move(edge: .top).combined(with: .opacity)))
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.9), value: line)
        }
        .clipped()
    }

    private func currentText(at date: Date) -> String? {
        guard enabled, player.nowPlaying.isPlaying,
              case .synced(let lines) = player.lyrics,
              let i = player.lyrics.currentIndex(at: player.nowPlaying.livePosition(at: date)),
              !lines[i].text.isEmpty else { return nil }
        return lines[i].text
    }
}
