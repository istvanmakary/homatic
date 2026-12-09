import SwiftUI

/// Loading state: the icon's house + heartbeat with the cyan → violet gradient flowing through it, and a caption.
/// Fades in only after `delay`, so short loads don't flash it. With Reduce Motion (or `animates: false`,
/// for screenshots) the gradient stands still; `animates: false` also shows it at once.
struct LoadingView: View {
    var text = String(localized: "Loading…")
    var animates = true
    @State private var shown = false

    private static let delay: Duration = .milliseconds(300)

    var body: some View {
        VStack(spacing: 18) {
            FlowingHouseMark(animates: animates)
                .frame(width: 112, height: 96)
                .accessibilityHidden(true)
            Text(text)
                .font(Typo.header)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .opacity(shown || !animates ? 1 : 0)
        .task {
            guard animates else { return }
            try? await Task.sleep(for: Self.delay)
            withAnimation(.easeIn(duration: 0.25)) { shown = true }
        }
    }
}

/// The icon's house with the cyan → violet gradient flowing through it, and its glow. Stands still with Reduce Motion
/// or `animates: false` (screenshots).
struct FlowingHouseMark: View {
    var animates = true
    var glow: CGFloat = 10
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Seconds for one full pass of the gradient.
    private static let period: TimeInterval = 2.4

    var body: some View {
        TimelineView(.animation(paused: !moving)) { t in
            let phase = moving ? t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.period) / Self.period : 0
            let g = Self.gradient(phase)
            HouseMark().fill(g)
                .background(HouseMark().fill(g).blur(radius: glow).opacity(0.7)) // the icon's glow
        }
    }

    private var moving: Bool { animates && !reduceMotion }

    /// Two cyan → blue → violet cycles over 4 view lengths, slid by 2 per period: seamless loop.
    static func gradient(_ phase: Double) -> LinearGradient {
        let x0 = -2 * phase
        return LinearGradient(colors: [Theme.cyan, Theme.accent, Theme.violet, Theme.accent,
                                       Theme.cyan, Theme.accent, Theme.violet, Theme.accent, Theme.cyan],
                              startPoint: UnitPoint(x: x0, y: x0), endPoint: UnitPoint(x: x0 + 4, y: x0 + 4))
    }
}

/// The app icon's house: outline, chimney and heartbeat, traced from the 1024 px icon and scaled to fit.
struct HouseMark: Shape {
    /// The mark's extent on the icon (incl. stroke widths).
    private static let bounds = CGRect(x: 118, y: 178, width: 788, height: 666)

    func path(in rect: CGRect) -> Path {
        let b = Self.bounds
        let s = min(rect.width / b.width, rect.height / b.height)
        let ox = rect.midX - b.midX * s, oy = rect.midY - b.midY * s
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }

        var outline = Path()
        outline.addLines([p(150, 518), p(512, 210), p(874, 518)])
        outline.move(to: p(232, 450))
        outline.addArc(tangent1End: p(232, 812), tangent2End: p(792, 812), radius: 64 * s)
        outline.addArc(tangent1End: p(792, 812), tangent2End: p(792, 450), radius: 64 * s)
        outline.addLine(to: p(792, 450))

        var heartbeat = Path()
        heartbeat.addLines([p(300, 607), p(395, 598), p(435, 645), p(508, 465), p(575, 710), p(622, 622), p(728, 607)])

        // Block on the right slope: square-ish top, bottom follows the roof line.
        var chimney = Path()
        chimney.move(to: p(705, 380))
        chimney.addArc(tangent1End: p(705, 225), tangent2End: p(815, 225), radius: 24 * s)
        chimney.addArc(tangent1End: p(815, 225), tangent2End: p(815, 470), radius: 24 * s)
        chimney.addLine(to: p(815, 470))
        chimney.closeSubpath()

        // Union, not addPath: overlapping parts with opposite winding would cut holes into each other.
        return outline.strokedPath(StrokeStyle(lineWidth: 68 * s, lineCap: .round, lineJoin: .round))
            .union(heartbeat.strokedPath(StrokeStyle(lineWidth: 44 * s, lineCap: .round, lineJoin: .round)))
            .union(chimney)
    }
}
