import SwiftUI

/// App look, taken from the icon: deep navy with a cyan → violet glow.
enum Theme {
    static let cyan = Color(red: 0.37, green: 0.85, blue: 1.0)
    static let violet = Color(red: 0.58, green: 0.45, blue: 1.0)
    static let accent = Color(red: 0.45, green: 0.62, blue: 1.0)
    static let accentGradient = LinearGradient(colors: [cyan, violet], startPoint: .leading, endPoint: .trailing)

    static let badgeHeight: CGFloat = 40
}
