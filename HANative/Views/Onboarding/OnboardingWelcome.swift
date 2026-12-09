import SwiftUI

/// The first page: the glowing house, the wordmark, three things the app does, page dots and "Continue".
struct OnboardingWelcome: View {
    /// Dots: this page + the numbered steps.
    let pages: Int
    var animates = true
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 26) {
                    VStack(spacing: 14) {
                        FlowingHouseMark(animates: animates, glow: 18)
                            .frame(width: 150, height: 128)
                            .accessibilityHidden(true)
                        Wordmark(size: 40)
                    }
                    .padding(.top, 36)
                    VStack(spacing: 8) {
                        Text("Welcome to Homatic!").font(.system(.title2, design: .rounded, weight: .bold))
                        Text("A native Home Assistant app.").font(.system(.body, design: .rounded))
                            .foregroundStyle(.secondary)
                        Text("Get started in a few simple steps").font(.system(.subheadline, design: .rounded))
                            .foregroundStyle(.tertiary)
                    }
                    .multilineTextAlignment(.center)
                    HStack(alignment: .top, spacing: 12) {
                        feature("house.fill", "Control your home")
                        feature("square.grid.2x2.fill", "Custom dashboards")
                        feature("bell.badge.fill", "Smart notifications")
                    }
                    .fixedSize(horizontal: false, vertical: true) // all three as tall as the tallest
                }
                .padding(.horizontal, 22)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            VStack(spacing: 18) {
                HStack(spacing: 7) {
                    ForEach(0..<pages, id: \.self) { i in
                        Capsule()
                            .fill(i == 0 ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(.quaternary))
                            .frame(width: i == 0 ? 20 : 7, height: 7)
                    }
                }
                .accessibilityHidden(true)
                PrimaryButton(title: "Continue", action: onContinue)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 20)
            .frame(maxWidth: 520)
        }
        .background(OnboardingBackground())
    }

    private func feature(_ symbol: String, _ title: LocalizedStringKey) -> some View {
        VStack(spacing: 10) {
            IconTile(symbol: symbol, size: 48)
            Text(title)
                .font(Typo.caption)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.vertical, 14)
        .padding(.horizontal, 6)
        .glassBackground(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
