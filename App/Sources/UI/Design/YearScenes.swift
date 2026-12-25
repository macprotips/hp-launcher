import SwiftUI

/// What sets each year apart: the train, the flying car, the lake and its wraiths.
extension NightScene {
    /// Year I: a steam train crossing a stone viaduct toward the castle, smoke trailing back.
    func drawTrain(_ c: inout GraphicsContext, _ size: CGSize, _ p: ScenePalette, color: Color) {
        let w = size.width, h = size.height, s = h / 660
        let deckY = h * 0.648, left = -w * 0.02, right = w * 0.545
        // One block of stone with the arches cut out; its piers run down behind the ridges.
        var viaduct = Path(CGRect(x: left, y: deckY, width: right - left, height: h - deckY + 2))
        let span = 46 * s
        var x = left + 4 * s
        while x + span < right {
            let arch = CGRect(x: x + 7 * s, y: deckY + 12 * s, width: span - 14 * s, height: h)
            viaduct.addPath(Path(roundedRect: arch, cornerRadii: RectangleCornerRadii(topLeading: arch.width / 2, topTrailing: arch.width / 2)))
            x += span
        }
        c.fill(viaduct, with: .color(p.farHill.mix(with: color, by: 0.55)), style: FillStyle(eoFill: true))
        c.fill(Path(CGRect(x: left, y: deckY - 1.5 * s, width: right - left, height: 1.5 * s)), with: .color(color))   // rails

        // The train on the rails, smoke trailing back from the chimney.
        let train = Silhouette.train(rail: CGPoint(x: w * 0.05, y: deckY - 1.5 * s), unit: 1.62 * s, carriages: 3)
        c.fill(train.body, with: .color(color))
        c.fill(train.lit, with: .color(Theme.candle.opacity(0.85)))
        var smoke = c
        smoke.addFilter(.blur(radius: 4 * s))
        for i in 0..<8 {
            let t = CGFloat(i), r = (8 + t * 5) * s
            smoke.fill(Path(ellipseIn: CGRect(x: train.chimney.x - r * 0.5 - t * 24 * s, y: train.chimney.y - 6 * s - t * 5 * s - r / 2,
                                              width: r * 1.4, height: r)),
                       with: .color(p.horizon.opacity(0.30 - Double(i) * 0.03)))
        }
    }

    /// Year II: the flying car diving straight at the willow, headlights on its branches.
    func drawFlyingCar(_ c: inout GraphicsContext, _ size: CGSize, _ p: ScenePalette, target: CGPoint) {
        let w = size.width, h = size.height, s = h / 660
        let rect = CGRect(x: w * 0.17, y: h * 0.34, width: 68 * s, height: 33 * s)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let distance = hypot(target.x - center.x, target.y - center.y)
        var aimed = c
        aimed.translateBy(x: center.x, y: center.y)
        aimed.rotate(by: .radians(atan2(target.y - center.y, target.x - center.x)))
        aimed.translateBy(x: -center.x, y: -center.y)
        // Headlight beams reaching the tree.
        let reach = distance - rect.width / 2
        var beam = Path()
        beam.move(to: CGPoint(x: rect.maxX - 2 * s, y: rect.minY + rect.height * 0.5))
        beam.addLine(to: CGPoint(x: rect.maxX + reach, y: rect.midY - 30 * s))
        beam.addLine(to: CGPoint(x: rect.maxX + reach, y: rect.midY + 26 * s))
        beam.closeSubpath()
        aimed.fill(beam, with: .linearGradient(Gradient(colors: [Theme.candle.opacity(0.34), Theme.candle.opacity(0.08), .clear]),
                                               startPoint: CGPoint(x: rect.maxX, y: rect.midY), endPoint: CGPoint(x: rect.maxX + reach, y: rect.midY)))
        // Speed lines streaming off the back.
        for (i, dy) in [-5.0, 1.5, 7.0].enumerated() {
            let length = (70 - CGFloat(i) * 16) * s, y = rect.midY + dy * s
            aimed.stroke(Path { $0.move(to: CGPoint(x: rect.minX - 4 * s, y: y)); $0.addLine(to: CGPoint(x: rect.minX - 4 * s - length, y: y)) },
                         with: .linearGradient(Gradient(colors: [p.horizon.opacity(0.55), .clear]),
                                               startPoint: CGPoint(x: rect.minX, y: y), endPoint: CGPoint(x: rect.minX - length, y: y)),
                         style: StrokeStyle(lineWidth: 1.2 * s, lineCap: .round))
        }
        aimed.fill(Silhouette.vintageCar(.init(rect: rect)), with: .color(p.castle))
        let headlight = CGRect(x: rect.maxX - 4 * s, y: rect.minY + rect.height * 0.44, width: 3.5 * s, height: 3.5 * s)
        aimed.fill(Path(ellipseIn: headlight), with: .color(Theme.candle))
    }

    /// Year III: the castle and the moon reflected in a still lake.
    func drawLake(_ c: inout GraphicsContext, _ size: CGSize, _ p: ScenePalette, hill: Path, castle: (shape: Path, lit: Path)) {
        let w = size.width, h = size.height, s = h / 660, waterline = h * 0.70
        let water = CGRect(x: 0, y: waterline, width: w, height: h - waterline)
        c.fill(Path(water), with: .linearGradient(Gradient(colors: [p.mid.mix(with: p.farHill, by: 0.45), p.farHill]),
                                                  startPoint: CGPoint(x: 0, y: waterline), endPoint: CGPoint(x: 0, y: h * 0.82)))
        var mirror = c
        mirror.clip(to: Path(water))
        mirror.opacity = 0.45
        mirror.translateBy(x: 0, y: waterline * 2); mirror.scaleBy(x: 1, y: -1)
        mirror.fill(hill, with: .color(p.farHill.mix(with: p.nearHill, by: 0.4)))
        mirror.fill(castle.shape, with: .color(p.farHill.mix(with: p.nearHill, by: 0.4)))
        mirror.fill(castle.lit, with: .color(Theme.candle.opacity(0.6)))
        // Moonlight as wavy ripples narrowing toward the shore, plus a faint swell elsewhere.
        func ripple(_ cx: CGFloat, _ y: CGFloat, _ width: CGFloat, _ phase: CGFloat, _ alpha: Double, _ line: CGFloat) {
            var path = Path()
            let steps = max(8, Int(width / (2 * s)))
            for i in 0...steps {
                let x = cx - width / 2 + width * CGFloat(i) / CGFloat(steps)
                let point = CGPoint(x: x, y: y + sin(x / (9 * s) + phase) * 1.1 * s)
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            c.stroke(path, with: .linearGradient(Gradient(colors: [.clear, .white.opacity(alpha), .clear]),
                                                 startPoint: CGPoint(x: cx - width / 2, y: y), endPoint: CGPoint(x: cx + width / 2, y: y)),
                     style: StrokeStyle(lineWidth: line, lineCap: .round))
        }
        let moonX = w * Self.moonX
        for i in 0..<10 {
            let t = CGFloat(i)
            ripple(moonX + (i % 2 == 0 ? 3 : -5) * s, waterline + (4 + t * 6.5) * s, (78 - t * 5.5) * s, t * 1.7, 0.42 - Double(i) * 0.032, 1.5 * s)
        }
        ripple(w * 0.62, h * 0.716, w * 0.08, 12.4, 0.07, 1 * s)
        c.fill(Path(CGRect(x: 0, y: waterline, width: w, height: 1 * s)), with: .color(p.horizon.opacity(0.5)))   // far shore
    }

    /// Year III: tall hooded wraiths drifting low over the water.
    func drawWraiths(_ c: inout GraphicsContext, _ size: CGSize, _ p: ScenePalette) {
        let w = size.width, h = size.height, s = h / 660
        for (i, spot) in [(0.40, 0.46, 1.0), (0.50, 0.52, 0.8), (0.31, 0.53, 0.7)].enumerated() {
            let height = 88 * s * spot.2
            let frame = Silhouette.Frame(rect: CGRect(x: w * spot.0, y: h * spot.1, width: height * 0.5, height: height))
            let wraith = Silhouette.wraith(frame)
            var figure = c
            figure.opacity = 0.92 - Double(i) * 0.12
            let shade = GraphicsContext.Shading.linearGradient(Gradient(colors: [p.castle, p.castle.opacity(0.15)]),
                                                               startPoint: frame.rect.origin, endPoint: CGPoint(x: frame.rect.minX, y: frame.rect.maxY))
            figure.fill(wraith, with: shade)
        }
    }
}
