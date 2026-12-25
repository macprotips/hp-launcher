import SwiftUI

/// The night landscape behind each game, drawn back to front: sky, mountains, castle, the year's
/// scene, two ridges. Each layer overlaps the one behind it so nothing floats. See docs/Design.md.
struct NightScene: View {
    let game: GameID

    var body: some View {
        let palette = ScenePalette(game)
        // Separate layers so only the twinkling stars redraw each frame.
        ZStack {
            Canvas { context, size in
                drawSky(&context, size, palette)
                drawStars(&context, size)
            }
            TwinklingStars(moon: CGPoint(x: Self.moonX, y: Self.moonY))
            Canvas { context, size in
                drawMoon(&context, size, palette)
                drawLandscape(&context, size, palette)
            }
        }
        .animation(.easeInOut(duration: 0.7), value: game)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var moonPhase: Double {
        switch game { case .hp1: 0.28; case .hp2: 0.55; case .hp3: 1.0 }
    }

    static let moonX = 0.80, moonY = 0.22

    private func drawSky(_ c: inout GraphicsContext, _ size: CGSize, _ p: ScenePalette) {
        let rect = CGRect(origin: .zero, size: size)
        c.fill(Path(rect), with: .linearGradient(Gradient(stops: [
            .init(color: p.zenith, location: 0), .init(color: p.mid, location: 0.55), .init(color: p.horizon, location: 1),
        ]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
    }

    private func drawStars(_ c: inout GraphicsContext, _ size: CGSize) {
        var random = FixedRandom(seed: 0x5EED_0F_5747)
        for _ in 0..<220 {
            let y = pow(random.next(), 1.6) * size.height * 0.7   // denser high in the sky
            let x = random.next() * size.width
            let r = 0.5 + pow(random.next(), 3) * 1.6
            let a = (0.25 + random.next() * 0.6) * (1 - y / (size.height * 0.75))
            c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(a)))
        }
    }

    private func drawMoon(_ c: inout GraphicsContext, _ size: CGSize, _ p: ScenePalette) {
        let radius = min(size.width, size.height) * 0.055
        let center = CGPoint(x: size.width * Self.moonX, y: size.height * Self.moonY)
        let disk = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let light = Color(red: 0.97, green: 0.95, blue: 0.89)
        // A wide soft halo and a tighter glow, both stronger the fuller the moon.
        c.fill(Path(ellipseIn: disk.insetBy(dx: -radius * 4, dy: -radius * 4)),
               with: .radialGradient(Self.glow(p.moonGlow, 0.22 * moonPhase + 0.05),
                                     center: center, startRadius: radius, endRadius: radius * 5))
        c.fill(Path(ellipseIn: disk.insetBy(dx: -radius * 0.8, dy: -radius * 0.8)),
               with: .radialGradient(Self.glow(light, 0.2 * moonPhase * moonPhase),
                                     center: center, startRadius: radius * 0.9, endRadius: radius * 1.8))
        // Earthshine: the unlit part of a crescent glows faintly.
        if moonPhase < 0.4 { c.fill(Path(ellipseIn: disk), with: .color(light.opacity(0.025))) }
        // The lit part: a shaded disk with faint seas, minus a shifted disk for the phase.
        c.drawLayer { layer in
            layer.fill(Path(ellipseIn: disk), with: .radialGradient(
                Gradient(colors: [light, Color(red: 0.90, green: 0.86, blue: 0.76)]),
                center: CGPoint(x: center.x - radius * 0.3, y: center.y - radius * 0.3), startRadius: 0, endRadius: radius * 1.5))
            var seas = layer
            seas.addFilter(.blur(radius: radius * 0.06))
            for (x, y, rx, ry, a) in [(0.28, -0.22, 0.30, 0.24, 0.10), (0.38, 0.22, 0.22, 0.18, 0.08), (-0.05, 0.05, 0.16, 0.20, 0.07),
                                       (0.08, -0.42, 0.14, 0.10, 0.06), (-0.30, 0.40, 0.18, 0.12, 0.05)] as [(CGFloat, CGFloat, CGFloat, CGFloat, Double)] {
                let sea = CGRect(x: center.x + (x - rx) * radius, y: center.y + (y - ry) * radius, width: rx * 2 * radius, height: ry * 2 * radius)
                seas.fill(Path(ellipseIn: sea),
                          with: .color(Color(red: 0.55, green: 0.52, blue: 0.48).opacity(a)))
            }
            if moonPhase < 1 {
                layer.blendMode = .destinationOut
                let shift = radius * 2 * moonPhase
                var cut = layer
                cut.addFilter(.blur(radius: radius * 0.03))   // a soft terminator, not a hard edge
                cut.fill(Path(ellipseIn: disk.offsetBy(dx: -shift - radius * 0.05, dy: -radius * 0.06)), with: .color(.black))
            }
        }
    }

    /// Fades out along a curve. A straight fade ends in a visible ring.
    private static func glow(_ color: Color, _ opacity: Double) -> Gradient {
        Gradient(colors: stride(from: 1.0, through: 0, by: -0.125).map { color.opacity(opacity * $0 * $0) })
    }

    // MARK: Landscape

    /// A smooth ground line through points given as fractions of the window, filled down to the bottom.
    private func ground(_ points: [(CGFloat, CGFloat)], _ size: CGSize) -> Path {
        let pts = points.map { CGPoint(x: $0.0 * size.width, y: $0.1 * size.height) }
        var path = Path()
        path.move(to: CGPoint(x: pts[0].x, y: size.height + 1))
        path.addLine(to: pts[0])
        for i in 1..<pts.count {
            path.addQuadCurve(to: CGPoint(x: (pts[i - 1].x + pts[i].x) / 2, y: (pts[i - 1].y + pts[i].y) / 2), control: pts[i - 1])
        }
        path.addLine(to: pts[pts.count - 1])
        path.addLine(to: CGPoint(x: pts[pts.count - 1].x, y: size.height + 1))
        path.closeSubpath()
        return path
    }

    private func drawLandscape(_ c: inout GraphicsContext, _ size: CGSize, _ p: ScenePalette) {
        let w = size.width, h = size.height, s = h / 660
        let distant = p.farHill.mix(with: p.horizon, by: 0.38)
        let middle = p.farHill.mix(with: p.nearHill, by: 0.6)

        // Distant mountains, pale with haze.
        c.fill(ground([(-0.02, 0.66), (0.08, 0.61), (0.18, 0.645), (0.30, 0.60), (0.42, 0.65), (0.52, 0.63), (0.62, 0.60),
                       (0.74, 0.585), (0.86, 0.61), (1.02, 0.60)], size), with: .color(distant))

        // The castle on its hill, one silhouette: the towers run down into the hill.
        let hill = ground([(0.46, 0.90), (0.55, 0.74), (0.61, 0.66), (0.66, 0.632), (0.72, 0.625), (0.80, 0.628),
                           (0.86, 0.645), (0.93, 0.69), (1.02, 0.72)], size)
        var castle = Self.castlePaths(base: CGPoint(x: w * 0.72, y: h * 0.628), scale: h / 760)
        if game == .hp3 {
            // Seen from across the lake: the castle faces the other way.
            let mirror = CGAffineTransform(translationX: w * 0.72 * 2, y: 0).scaledBy(x: -1, y: 1)
            castle = (castle.shape.applying(mirror), castle.lit.applying(mirror))
        }
        c.fill(hill, with: .color(p.farHill))
        c.fill(castle.shape, with: .color(p.farHill))
        drawWindows(&c, castle.lit, s)

        if game == .hp3 { drawLake(&c, size, p, hill: hill, castle: castle) }

        // Mist settling in the valley below the castle.
        c.fill(Path(CGRect(x: 0, y: h * 0.62, width: w, height: h * 0.2)), with: .linearGradient(
            Gradient(colors: [.clear, p.horizon.opacity(0.22), .clear]),
            startPoint: CGPoint(x: 0, y: h * 0.62), endPoint: CGPoint(x: 0, y: h * 0.82)))

        // The year's scene, then the middle ridge it stands on or disappears behind.
        var ridge: [(CGFloat, CGFloat)] = [(-0.02, 0.80), (0.12, 0.785), (0.26, 0.76), (0.40, 0.775), (0.55, 0.80),
                                           (0.70, 0.785), (0.85, 0.77), (1.02, 0.79)]
        switch game {
        case .hp1:
            drawTrain(&c, size, p, color: p.castle)
            // The far end of the viaduct runs into this rise.
            ridge = [(-0.02, 0.80), (0.14, 0.785), (0.30, 0.77), (0.42, 0.74), (0.50, 0.67), (0.56, 0.636), (0.62, 0.68),
                     (0.70, 0.76), (0.85, 0.775), (1.02, 0.79)]
        case .hp2:
            let willow = CGPoint(x: w * 0.40, y: h * 0.75)
            drawFlyingCar(&c, size, p, target: CGPoint(x: willow.x + 8 * s, y: willow.y - 110 * s))
            c.fill(Silhouette.willow(base: willow, scale: s), with: .color(middle))
            ridge = [(-0.02, 0.80), (0.14, 0.79), (0.27, 0.775), (0.34, 0.74), (0.40, 0.728), (0.46, 0.74), (0.56, 0.79),
                     (0.72, 0.785), (0.86, 0.77), (1.02, 0.79)]
        case .hp3:
            drawWraiths(&c, size, p)
        }
        c.fill(ground(ridge, size), with: .color(middle))

        // Near ridge, darkest, framing the title.
        c.fill(ground([(-0.02, 0.86), (0.20, 0.83), (0.40, 0.875), (0.58, 0.885), (0.75, 0.85), (0.90, 0.82), (1.02, 0.83)], size),
               with: .color(p.nearHill))
        // Darken the lower left so the title always reads.
        c.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(stops: [.init(color: p.nearHill.opacity(0.92), location: 0), .init(color: p.nearHill.opacity(0.7), location: 0.45),
                             .init(color: .clear, location: 1)]),
            center: CGPoint(x: w * 0.12, y: h * 1.02), startRadius: 0, endRadius: w * 0.62))
    }

    private func drawWindows(_ c: inout GraphicsContext, _ lit: Path, _ s: CGFloat) {
        var glow = c
        glow.addFilter(.blur(radius: 3 * s))
        glow.fill(lit, with: .color(Theme.candle.opacity(0.9)))
        c.fill(lit, with: .color(Theme.candle))
    }

    /// A small, generic castle: towers with pointed roofs and a handful of lit windows.
    /// The walls run well below `base` so the hill drawn with it always covers their feet.
    static func castlePaths(base: CGPoint, scale s: CGFloat) -> (shape: Path, lit: Path) {
        struct Tower { let x, width, height, roof: CGFloat }
        let towers = [Tower(x: -96, width: 16, height: 58, roof: 20), Tower(x: -70, width: 46, height: 34, roof: 0),
                      Tower(x: -30, width: 20, height: 92, roof: 30), Tower(x: -11, width: 67, height: 48, roof: 0),
                      Tower(x: 52, width: 14, height: 70, roof: 24), Tower(x: 65, width: 45, height: 30, roof: 0),
                      Tower(x: 108, width: 12, height: 50, roof: 16)]
        var shape = Path(), lit = Path()
        for t in towers {
            let left = base.x + t.x * s, top = base.y - t.height * s, width = t.width * s
            shape.addRect(CGRect(x: left, y: top, width: width, height: (t.height + 50) * s))
            if t.roof > 0 {
                shape.move(to: CGPoint(x: left - 2 * s, y: top))
                shape.addLine(to: CGPoint(x: left + width / 2, y: top - t.roof * s))
                shape.addLine(to: CGPoint(x: left + width + 2 * s, y: top))
                shape.closeSubpath()
            }
            if t.height > 45 {
                lit.addRect(CGRect(x: left + width / 2 - 1.2 * s, y: top + 12 * s, width: 2.4 * s, height: 4 * s))
            }
        }
        lit.addRect(CGRect(x: base.x + 6 * s, y: base.y - 30 * s, width: 2.4 * s, height: 3.6 * s))
        lit.addRect(CGRect(x: base.x + 28 * s, y: base.y - 30 * s, width: 2.4 * s, height: 3.6 * s))
        return (shape, lit)
    }
}
