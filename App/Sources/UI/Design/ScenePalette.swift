import SwiftUI

/// Colours for one year's sky, tuned so the title always reads.
struct ScenePalette {
    let zenith, mid, horizon, farHill, nearHill, castle, moonGlow: Color

    init(_ game: GameID) {
        func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r / 255, green: g / 255, blue: b / 255) }
        switch game {
        case .hp1: // warm plum dusk
            zenith = rgb(14, 12, 24); mid = rgb(38, 24, 44); horizon = rgb(92, 52, 62)
            farHill = rgb(30, 20, 32); nearHill = rgb(12, 9, 15); castle = rgb(22, 15, 25); moonGlow = rgb(255, 214, 170)
        case .hp2: // deep teal
            zenith = rgb(7, 14, 22); mid = rgb(16, 38, 50); horizon = rgb(40, 86, 96)
            farHill = rgb(12, 27, 34); nearHill = rgb(5, 11, 15); castle = rgb(9, 20, 26); moonGlow = rgb(200, 236, 230)
        case .hp3: // cold indigo under a full moon
            zenith = rgb(8, 9, 24); mid = rgb(22, 26, 62); horizon = rgb(66, 74, 128)
            farHill = rgb(17, 19, 44); nearHill = rgb(7, 8, 19); castle = rgb(12, 13, 32); moonGlow = rgb(214, 222, 255)
        }
    }
}
