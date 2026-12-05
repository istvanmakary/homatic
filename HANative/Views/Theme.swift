import SwiftUI

/// App look, taken from the icon: deep navy with a cyan → violet glow.
enum Theme {
    static let cyan = Color(red: 0.37, green: 0.85, blue: 1.0)
    static let violet = Color(red: 0.58, green: 0.45, blue: 1.0)
    static let accent = Color(red: 0.45, green: 0.62, blue: 1.0)
    static let accentGradient = LinearGradient(colors: [cyan, violet], startPoint: .leading, endPoint: .trailing)

    static let badgeHeight: CGFloat = 40
}

struct AppBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            LinearGradient(colors: scheme == .dark
                           ? [Color(red: 0.06, green: 0.10, blue: 0.21), Color(red: 0.03, green: 0.05, blue: 0.12)]
                           : [Color(red: 0.93, green: 0.95, blue: 1.0), Color(red: 0.97, green: 0.96, blue: 1.0)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Theme.violet.opacity(scheme == .dark ? 0.22 : 0.10), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 420)
            RadialGradient(colors: [Theme.cyan.opacity(scheme == .dark ? 0.14 : 0.08), .clear],
                           center: .bottomLeading, startRadius: 0, endRadius: 460)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Tab bar in the app's colours; on iOS 26+ it also shrinks while scrolling down.
    @ViewBuilder func themedTabBar() -> some View {
        if #available(iOS 26.0, *) {
            self.tint(Theme.accent).tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self.tint(Theme.accent)
                .toolbarBackground(.ultraThinMaterial, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
        }
    }
}

/// Type scale – SF Pro Rounded on Dynamic Type styles, tabular digits for values.
enum Typo {
    static let sectionTitle = Font.system(.title3, design: .rounded, weight: .bold)
    static let sectionSubtitle = Font.system(.subheadline, design: .rounded, weight: .medium)
    static let cardTitle = Font.system(.callout, design: .rounded, weight: .semibold)
    static let header = Font.system(.subheadline, design: .rounded, weight: .medium)
    static let tileName = Font.system(.subheadline, design: .rounded, weight: .semibold)
    static let tileValue = Font.system(.footnote, design: .rounded, weight: .medium).monospacedDigit()
    static let rowName = Font.system(.subheadline, design: .rounded)
    static let rowValue = Font.system(.subheadline, design: .rounded, weight: .medium).monospacedDigit()
    static let badgeLabel = Font.system(.caption2, design: .rounded, weight: .semibold)
    static let badgeValue = Font.system(.footnote, design: .rounded, weight: .semibold).monospacedDigit()
    static let caption = Font.system(.caption, design: .rounded, weight: .medium)
    static let bigValue = Font.system(.title2, design: .rounded, weight: .semibold).monospacedDigit()
}
