import SwiftUI
import AppKit

// MARK: - Settings

/// How album art is presented everywhere in Notchify.
enum ArtworkStyle: String, CaseIterable, Identifiable, Codable {
    case cover      // rounded album cover
    case vinyl      // spinning record with the cover as its label
    case sleeve     // cover with the record sliding out of it

    var id: String { rawValue }
    var label: String {
        switch self {
        case .cover: "Album cover"
        case .vinyl: "Vinyl record"
        case .sleeve: "Record in sleeve"
        }
    }

    static let storageKey = "artworkStyle"

    /// Read from the App Group so the widget follows the app's setting.
    static var current: ArtworkStyle {
        SharedStore.defaults?.string(forKey: storageKey).flatMap(ArtworkStyle.init(rawValue:)) ?? .vinyl
    }
}

// MARK: - Colours from the cover

/// Two colours sampled from the album cover, used for accents, glows and backgrounds.
struct AlbumPalette: Codable, Equatable {
    var primary: RGB
    var secondary: RGB

    struct RGB: Codable, Equatable {
        var r: Double, g: Double, b: Double
        var color: Color { Color(red: r, green: g, blue: b) }
    }

    /// Spotify green on near-black, used before any art has loaded.
    static let fallback = AlbumPalette(primary: RGB(r: 0.12, g: 0.84, b: 0.38),
                                       secondary: RGB(r: 0.10, g: 0.10, b: 0.14))

    var accent: Color { primary.color }
    var background: Color { secondary.color }

    /// Picks the most vivid colour as the accent and the average colour as the backdrop.
    /// Works on an 12×12 downsample, so it costs well under a millisecond.
    static func extract(from image: NSImage) -> AlbumPalette {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return .fallback }
        let side = 12
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let ctx = CGContext(data: &pixels, width: side, height: side, bitsPerComponent: 8,
                                  bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .fallback }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))

        var sum = (r: 0.0, g: 0.0, b: 0.0)
        var best = RGB(r: 0.12, g: 0.84, b: 0.38)
        var bestScore = -1.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]) / 255, g = Double(pixels[i + 1]) / 255, b = Double(pixels[i + 2]) / 255
            sum.r += r; sum.g += g; sum.b += b
            let maxC = max(r, g, b), minC = min(r, g, b)
            let saturation = maxC == 0 ? 0 : (maxC - minC) / maxC
            // Prefer saturated, mid-to-bright colours; avoid near-black and near-white.
            let score = saturation * (1 - abs(maxC - 0.75))
            if score > bestScore { bestScore = score; best = RGB(r: r, g: g, b: b) }
        }
        let n = Double(side * side)
        let avg = RGB(r: sum.r / n, g: sum.g / n, b: sum.b / n)

        // Greyscale covers: keep a neutral, readable accent.
        if bestScore < 0.12 { best = RGB(r: 0.9, g: 0.9, b: 0.92) }
        return AlbumPalette(primary: best.brightened(min: 0.55), secondary: avg.darkened(to: 0.28))
    }
}

private extension AlbumPalette.RGB {
    /// Make sure the accent reads on black.
    func brightened(min target: Double) -> Self {
        let m = max(r, g, b)
        guard m < target, m > 0 else { return self }
        let k = target / m
        return .init(r: Swift.min(1, r * k), g: Swift.min(1, g * k), b: Swift.min(1, b * k))
    }
    /// Keep backgrounds dark enough for white text.
    func darkened(to ceiling: Double) -> Self {
        let m = max(r, g, b)
        guard m > ceiling else { return self }
        let k = ceiling / m
        return .init(r: r * k, g: g * k, b: b * k)
    }
}

private struct PaletteKey: EnvironmentKey { static let defaultValue = AlbumPalette.fallback }
extension EnvironmentValues {
    var albumPalette: AlbumPalette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

// MARK: - Artwork view

/// Album art in the chosen style. `size` is the height; sleeve mode is wider.
struct ArtworkView: View {
    let image: NSImage?
    let size: CGFloat
    var radius: CGFloat = 12
    var style: ArtworkStyle = .cover
    var isPlaying = false
    /// Widgets can't animate continuously, so they draw a still record.
    var animated = true
    /// Changes when the track changes, to drive the swap animation.
    var trackID: String = ""

    var body: some View {
        switch style {
        case .cover:
            cover(size: size)
                .shadow(color: .black.opacity(0.35), radius: size * 0.08, y: size * 0.04)
        case .vinyl:
            VinylDisc(image: image, size: size, isPlaying: isPlaying, animated: animated)
                .id(trackID)
                .transition(.asymmetric(insertion: .scale(scale: 0.6).combined(with: .opacity),
                                        removal: .opacity))
        case .sleeve:
            // Record slides out further while playing, tucks back in when paused.
            ZStack(alignment: .leading) {
                VinylDisc(image: image, size: size * 0.94, isPlaying: isPlaying, animated: animated)
                    .offset(x: isPlaying ? size * 0.42 : size * 0.18)
                    .animation(.spring(response: 0.6, dampingFraction: 0.75), value: isPlaying)
                cover(size: size)
                    .shadow(color: .black.opacity(0.45), radius: size * 0.06, x: size * 0.03)
            }
            .frame(width: size * 1.45, height: size, alignment: .leading)
        }
    }

    private func cover(size: CGFloat) -> some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                    .id(trackID)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 1.15).combined(with: .opacity),
                        removal: .opacity))
            } else {
                LinearGradient(colors: [.gray.opacity(0.45), .gray.opacity(0.2)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "music.note").font(.system(size: size * 0.35)).foregroundStyle(.white.opacity(0.6))
            }
            // Subtle gloss so covers feel like printed sleeves, not flat images.
            LinearGradient(colors: [.white.opacity(0.18), .clear, .clear],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .blendMode(.plusLighter)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
    }
}

// MARK: - Vinyl

/// Keeps the record's angle between frames so it speeds up and slows down
/// like a real turntable instead of starting and stopping instantly.
final class TurntableState {
    private(set) var angle: Double = 0
    private var speed: Double = 0       // 0...1 of full speed
    private var last: Date?

    /// 33⅓ rpm is accurate but looks sluggish at small sizes; 45 rpm reads better.
    static let degreesPerSecond = 45.0 / 60 * 360

    func advance(to date: Date, playing: Bool) -> Double {
        let dt = last.map { min(0.1, date.timeIntervalSince($0)) } ?? 0
        last = date
        let target: Double = playing ? 1 : 0
        // Spin up in ~0.6 s, coast down in ~1.2 s.
        let rate = playing ? 1.8 : 0.9
        speed += (target - speed) * min(1, dt * rate * 3)
        if abs(target - speed) < 0.002 { speed = target }
        angle = (angle + speed * Self.degreesPerSecond * dt).truncatingRemainder(dividingBy: 360)
        return angle
    }

    var isMoving: Bool { speed > 0 }
}

struct VinylDisc: View {
    let image: NSImage?
    let size: CGFloat
    let isPlaying: Bool
    var animated = true
    @State private var turntable = TurntableState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if animated && !reduceMotion {
            TimelineView(.animation(minimumInterval: 1 / 60, paused: !isPlaying && !turntable.isMoving)) { ctx in
                disc(angle: turntable.advance(to: ctx.date, playing: isPlaying))
            }
        } else {
            disc(angle: 0)
        }
    }

    private func disc(angle: Double) -> some View {
        ZStack {
            // Spinning part: grooves + label.
            ZStack {
                Circle().fill(Color(white: 0.06))
                Canvas { ctx, sz in
                    let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
                    let outer = sz.width / 2
                    var r = outer * 0.97
                    var i = 0
                    while r > outer * 0.36 {
                        let path = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                        ctx.stroke(path, with: .color(.white.opacity(i % 3 == 0 ? 0.07 : 0.035)), lineWidth: 0.6)
                        r -= max(0.9, outer * 0.028)
                        i += 1
                    }
                }
                label
                    .frame(width: size * 0.38, height: size * 0.38)
                    .clipShape(Circle())
                // Small mark on the label so rotation is visible even on plain covers.
                Capsule().fill(.white.opacity(0.35))
                    .frame(width: size * 0.012 + 1, height: size * 0.05)
                    .offset(y: -size * 0.15)
            }
            .rotationEffect(.degrees(angle))

            // Fixed light reflection: stays put while the record turns, like real vinyl.
            Circle()
                .fill(AngularGradient(colors: [.clear, .white.opacity(0.16), .clear, .clear,
                                               .white.opacity(0.12), .clear, .clear],
                                      center: .center, angle: .degrees(-35)))
                .blendMode(.plusLighter)
            Circle().strokeBorder(.white.opacity(0.08), lineWidth: 0.6)
            // Spindle hole.
            Circle().fill(Color(white: 0.12)).frame(width: max(2, size * 0.035))
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.45), radius: size * 0.06, y: size * 0.03)
    }

    @ViewBuilder private var label: some View {
        if let image {
            Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
        } else {
            Circle().fill(LinearGradient(colors: [.green, .teal], startPoint: .top, endPoint: .bottom))
        }
    }
}

// MARK: - Ambient backdrop

/// Blurred, colour-matched cover used behind players, like Apple Music's lyrics view.
struct AmbientArtwork: View {
    let image: NSImage?
    let palette: AlbumPalette
    var blur: CGFloat = 50
    var dim: Double = 0.45

    var body: some View {
        ZStack {
            LinearGradient(colors: [palette.background, .black], startPoint: .top, endPoint: .bottom)
            if let image {
                // Overlay on Color.clear so the square art fills the container without
                // growing it (a bare .fill image made the container as tall as it was wide).
                Color.clear.overlay(
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                        .scaleEffect(1.6)
                        .blur(radius: blur)
                        .saturation(1.3)
                        .opacity(0.85)
                )
            }
            Color.black.opacity(dim)
        }
        .clipped()
    }
}
