import SwiftUI

/// Where a step sits in the flow and how it moves on. The step views get it from `OnboardingView` (or a story).
struct OnboardingNav {
    var steps: [OnboardingStep]
    var current: OnboardingStep
    var next: () -> Void = {}
    var back: (() -> Void)?
}

/// One onboarding page: logo + step indicator on top, the step's content scrolling, the primary button and an optional
/// "Later" at the bottom, on the wave background.
struct OnboardingPage<Content: View>: View {
    let nav: OnboardingNav
    let primary: LocalizedStringKey
    var primaryBusy = false
    var primaryDisabled = false
    let action: () -> Void
    /// "Later" under the button (skippable steps).
    var later: (() -> Void)?
    /// false: the content scrolls by itself (a `List`) and gets the remaining height.
    var scrolls = true
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 14) {
                ZStack {
                    OnboardingLogo()
                    if let back = nav.back {
                        HStack {
                            Button(action: back) {
                                Image(systemName: "chevron.left").font(.body.weight(.semibold))
                                    .frame(width: 36, height: 36)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(Text("Back"))
                            Spacer()
                        }
                    }
                }
                StepIndicator(steps: nav.steps, current: nav.current)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 6)
            if scrolls {
                ScrollView {
                    VStack(spacing: 20) { content }
                        .padding(.horizontal, 22)
                        .padding(.vertical, 16)
                        .frame(maxWidth: 520)
                        .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
            } else {
                VStack(spacing: 16) { content }
                    .padding(.top, 16)
                    .frame(maxWidth: 560, maxHeight: .infinity, alignment: .top)
            }
            VStack(spacing: 4) {
                PrimaryButton(title: primary, busy: primaryBusy, action: action)
                    .disabled(primaryDisabled || primaryBusy)
                if let later {
                    Button("Later", action: later)
                        .font(Typo.header)
                        .foregroundStyle(.secondary)
                        .frame(height: 36)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .frame(maxWidth: 520)
        }
        .background(OnboardingBackground())
    }
}

/// Small mark + "Homatic" wordmark.
struct OnboardingLogo: View {
    var body: some View {
        HStack(spacing: 8) {
            FlowingHouseMark(animates: false, glow: 4).frame(width: 26, height: 22)
            Wordmark(size: 20)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Homatic"))
    }
}

/// "Homatic" in the app's gradient.
struct Wordmark: View {
    var size: CGFloat
    var body: some View {
        Text(verbatim: "Homatic")
            .font(.system(size: size, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.accentGradient)
    }
}

/// Numbered circles joined by lines: done ✓, current filled with the gradient, the rest outlined.
struct StepIndicator: View {
    let steps: [OnboardingStep]
    let current: OnboardingStep

    var body: some View {
        let at = steps.firstIndex(of: current) ?? 0
        HStack(spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element) { i, step in
                if i > 0 {
                    Capsule()
                        .fill(i <= at ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(.quaternary))
                        .frame(height: 2)
                        .frame(maxWidth: 34)
                }
                dot(i, done: i < at, current: i == at)
                    .accessibilityLabel(Text(step.title))
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Step \(at + 1) of \(steps.count): \(steps[safe: at]?.title ?? "")"))
    }

    @ViewBuilder private func dot(_ i: Int, done: Bool, current: Bool) -> some View {
        ZStack {
            if done || current {
                Circle().fill(Theme.accentGradient)
                    .shadow(color: Theme.accent.opacity(current ? 0.6 : 0), radius: 6)
            } else {
                Circle().strokeBorder(.tertiary, lineWidth: 1.5)
            }
            if done {
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
            } else {
                Text("\(i + 1)").font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(current ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
            }
        }
        .frame(width: 26, height: 26)
    }
}

/// The gradient capsule button at the bottom of every page.
struct PrimaryButton: View {
    let title: LocalizedStringKey
    var busy = false
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(title).opacity(busy ? 0 : 1)
                if busy { ProgressView().tint(.white) }
            }
            .font(.system(.headline, design: .rounded))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Theme.accentGradient, in: Capsule())
            .shadow(color: Theme.violet.opacity(enabled ? 0.35 : 0), radius: 12, y: 4)
            .opacity(enabled || busy ? 1 : 0.5)
        }
        .buttonStyle(.plain)
    }
}

/// Step title + one-line explanation.
struct OnboardingTitle: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey

    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(.system(.title2, design: .rounded, weight: .bold))
            Text(subtitle).font(.system(.subheadline, design: .rounded)).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// SF Symbol on a soft gradient tile; `ring`: glowing rings around it (step heroes).
struct IconTile: View {
    let symbol: String
    var size: CGFloat = 44
    var ring = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(Theme.accentGradient)
            .frame(width: size, height: size)
            .background(
                LinearGradient(colors: [Theme.cyan.opacity(0.22), Theme.violet.opacity(0.22)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: shape)
            .overlay(shape.strokeBorder(Theme.accentGradient.opacity(scheme == .dark ? 0.45 : 0.35), lineWidth: 1))
            .background {
                if ring {
                    ZStack {
                        Circle().fill(Theme.accent.opacity(scheme == .dark ? 0.25 : 0.15)).blur(radius: size * 0.35)
                        Circle().strokeBorder(Theme.accentGradient.opacity(0.35), lineWidth: 1)
                            .frame(width: size * 1.7, height: size * 1.7)
                        Circle().strokeBorder(Theme.accentGradient.opacity(0.18), lineWidth: 1)
                            .frame(width: size * 2.3, height: size * 2.3)
                    }
                }
            }
            .frame(width: ring ? size * 2.3 : size, height: ring ? size * 2.3 : size)
            .accessibilityHidden(true)
    }
}

/// Icon tile + title + one-line detail.
struct BenefitRow: View {
    let symbol: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(spacing: 14) {
            IconTile(symbol: symbol, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typo.cardTitle)
                Text(detail).font(Typo.caption).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Green "Enabled ✓" capsule for a step whose permission is already given.
struct EnabledBadge: View {
    var body: some View {
        Label("Enabled", systemImage: "checkmark.circle.fill")
            .font(Typo.cardTitle)
            .foregroundStyle(.green)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.green.opacity(0.14), in: Capsule())
    }
}

/// `AppBackground` with soft gradient waves in the top-trailing and bottom-leading corners.
struct OnboardingBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let o = scheme == .dark ? 0.32 : 0.2
        ZStack {
            AppBackground()
            GeometryReader { geo in
                let w = geo.size.width
                Wave(phase: 0)
                    .fill(LinearGradient(colors: [Theme.cyan.opacity(o), Theme.violet.opacity(o * 0.6)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: w * 1.1, height: 150)
                    .rotationEffect(.degrees(180))
                    .blur(radius: 18)
                    .position(x: w * 0.6, y: 10)
                Wave(phase: 0.4)
                    .fill(LinearGradient(colors: [Theme.violet.opacity(o * 0.6), Theme.cyan.opacity(o)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: w * 1.1, height: 170)
                    .blur(radius: 22)
                    .position(x: w * 0.4, y: geo.size.height + 10)
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
    }
}

/// A gentle wave on top of a filled band (bottom edge of the rect).
struct Wave: Shape {
    var phase: Double

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let steps = 48
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            let y = rect.minY + rect.height * (0.45 + 0.25 * sin((t * 1.6 + phase) * .pi * 2) * (0.6 + 0.4 * t))
            p.addLine(to: CGPoint(x: rect.minX + rect.width * t, y: y))
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// Rounded glass card around a step's form / list content.
extension View {
    func onboardingCard(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassBackground(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
