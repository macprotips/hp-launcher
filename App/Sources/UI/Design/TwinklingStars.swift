import SwiftUI

/// The brighter stars, twinkling slowly. Kept clear of the moon; still under Reduce Motion.
struct TwinklingStars: View {
    let moon: CGPoint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var appearsActive

    private struct Star { let x, y, size, phase, speed, brightness: Double }
    private static let stars: [Star] = {
        var random = FixedRandom(seed: 0x57A2_5EED)
        return (0..<34).map { _ in
            Star(x: random.next(), y: 0.03 + pow(random.next(), 1.3) * 0.40, size: 1.1 + pow(random.next(), 2) * 1.6,
                 phase: random.next() * .pi * 2, speed: 0.25 + random.next() * 0.6, brightness: 0.45 + random.next() * 0.5)
        }
    }()

    var body: some View {
        // Paused in the background, so it costs nothing while a game runs.
        TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion || !appearsActive)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { c, size in
                let moonPoint = CGPoint(x: moon.x * size.width, y: moon.y * size.height)
                let keepClear = min(size.width, size.height) * 0.055 * 5
                for star in Self.stars {
                    let point = CGPoint(x: star.x * size.width, y: star.y * size.height)
                    guard hypot(point.x - moonPoint.x, point.y - moonPoint.y) > keepClear else { continue }
                    let alpha = star.brightness * (0.6 + 0.4 * sin(time * star.speed + star.phase))
                    let glow = star.size * 3.5
                    c.fill(Path(ellipseIn: CGRect(x: point.x - glow, y: point.y - glow, width: glow * 2, height: glow * 2)),
                           with: .radialGradient(Gradient(colors: [.white.opacity(alpha * 0.22), .clear]), center: point, startRadius: 0, endRadius: glow))
                    c.fill(Path(ellipseIn: CGRect(x: point.x - star.size / 2, y: point.y - star.size / 2, width: star.size, height: star.size)),
                           with: .color(Color(red: 1, green: 0.97, blue: 0.9).opacity(alpha)))
                }
            }
        }
    }
}

/// Repeatable random numbers from 0 to 1, so the stars are in the same place every time.
struct FixedRandom {
    var seed: UInt64

    mutating func next() -> Double {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Double(seed >> 32) / Double(UInt32.max)
    }
}
