import SwiftUI

/// Dashboard order and compatibility on one page: a drawn tab bar that follows the order live, and the draggable list
/// (`DashboardOrder`, the same setting as Profile → Dashboard order). "Done" opens the app.
struct OnboardingDashboardsStep: View {
    let nav: OnboardingNav
    let dashboards: [DashboardInfo]
    /// nil while the configs load.
    let reports: [String: DashboardCompatibility.Report]?
    @AppStorage(DashboardOrder.key) private var raw = ""

    var body: some View {
        let ordered = DashboardOrder.apply(dashboards, raw: raw)
        let tabs = DashboardOrder.tabs(ordered)
        let tabIDs = Set(tabs.map(\.id))
        OnboardingPage(nav: nav, primary: "Done", action: nav.next, later: nav.next, scrolls: false) {
            VStack(spacing: 16) {
                OnboardingTitle(title: "Your dashboards", subtitle: "Drag to reorder. The first 4 go to the tab bar.")
                TabBarPreview(tabs: tabs)
            }
            .padding(.horizontal, 22)
            List {
                ForEach(ordered) { d in
                    DashboardOrderRow(dashboard: d, inTabs: tabIDs.contains(d.id), reports: reports)
                }
                .onMove { from, to in
                    var ids = ordered.map(\.id)
                    ids.move(fromOffsets: from, toOffset: to)
                    raw = ids.joined(separator: "\n")
                }
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .contentMargins(.top, 0, for: .scrollContent)
            .animation(.default, value: raw)
        }
    }
}

/// The bottom bar as it will look: the tab dashboards + Profile, with brackets for "Tab bar" and "Under Profile".
struct TabBarPreview: View {
    let tabs: [DashboardInfo]

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(tabs) { d in item(Icons.symbol(mdi: d.icon, entity: nil), d.title, selected: d.id == tabs.first?.id) }
                item("person.crop.circle", String(localized: "Profile"), selected: false)
            }
            .padding(.vertical, 8).padding(.horizontal, 6)
            .glassBackground(Capsule())
            GeometryReader { geo in
                let inner = geo.size.width - 12
                let col = inner / CGFloat(tabs.count + 1)
                HStack(spacing: 0) {
                    bracket(String(localized: "Tab bar (\(tabs.count) dashboards)")).frame(width: col * CGFloat(tabs.count))
                    bracket(String(localized: "Under Profile")).frame(width: col)
                }
                .padding(.horizontal, 6)
            }
            .frame(height: 34)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(tabs.map(\.title).joined(separator: ", ")))
    }

    private func item(_ symbol: String, _ title: String, selected: Bool) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol).font(.system(size: 17, weight: .medium))
            Text(title).font(.system(size: 10, weight: .medium, design: .rounded)).lineLimit(1)
        }
        .foregroundStyle(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.secondary))
        .frame(maxWidth: .infinity)
    }

    private func bracket(_ label: String) -> some View {
        VStack(spacing: 3) {
            Bracket()
                .stroke(Theme.accentGradient.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                .frame(height: 9)
                .padding(.horizontal, 6)
            Text(label).font(Typo.badgeLabel).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

/// ⎵ with a small notch in the middle.
private struct Bracket: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let mid = r.midY
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + 6, y: mid), control: CGPoint(x: r.minX, y: mid))
        p.addLine(to: CGPoint(x: r.midX - 5, y: mid))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.midX + 5, y: mid))
        p.addLine(to: CGPoint(x: r.maxX - 6, y: mid))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX, y: mid))
        return p
    }
}
