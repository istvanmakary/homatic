import SwiftUI

/// The app-wide connection state: one glass capsule under the navigation bar, over every tab and pushed screen
/// (it sits on the `TabView`, so switching dashboards doesn't hide or re-animate it). Hidden while connected and settled.
struct ConnectionIndicator: View {
    @Environment(HAStore.self) private var store
    @State private var shown: ConnectionPill.Kind?

    var body: some View {
        let wanted = ConnectionPill.Kind(store.connection)
        ZStack {
            if let shown {
                ConnectionPill(kind: shown)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: shown)
        .allowsHitTesting(false)
        .task(id: wanted) {
            guard let wanted else { shown = nil; return }
            // A quick check after coming to the foreground shouldn't flash it.
            if shown == nil {
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard !Task.isCancelled else { return }
            }
            shown = wanted
        }
    }
}

struct ConnectionPill: View {
    enum Kind: Equatable {
        case connecting, offline

        @MainActor init?(_ c: HAConnection) {
            switch c.status {
            case .connected: if c.busy == nil { return nil } else { self = .connecting }
            case .connecting: self = .connecting
            case .disconnected, .failed: self = .offline
            }
        }
    }

    let kind: Kind

    var body: some View {
        HStack(spacing: 8) {
            switch kind {
            case .connecting:
                ProgressView().controlSize(.small)
                Text("Connecting…")
            case .offline:
                Image(systemName: "wifi.exclamationmark").foregroundStyle(.orange)
                Text("Disconnected")
            }
        }
        .font(.footnote.weight(.semibold))
        .fontDesign(.rounded)
        .padding(.horizontal, 14).padding(.vertical, 7)
        .glassBackground(Capsule())
        .accessibilityElement(children: .combine)
    }
}
