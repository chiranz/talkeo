import SwiftUI

/// The app's one accent: blue through violet to pink.
enum Neon {
    static let colors = [Color(red: 0.24, green: 0.56, blue: 1), Color(red: 0.62, green: 0.42, blue: 1),
                         Color(red: 1, green: 0.40, blue: 0.62)]
    static let line = LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
    static let ink = Color(red: 0.04, green: 0.04, blue: 0.07)

    static func ring(_ degrees: Double) -> AngularGradient {
        AngularGradient(colors: colors + [colors[0]], center: .center, angle: .degrees(degrees))
    }
}
