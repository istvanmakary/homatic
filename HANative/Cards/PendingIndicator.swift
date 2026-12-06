import SwiftUI

extension EnvironmentValues {
    /// The surrounding card's action is still running after 300 ms (`HAStore.slow`).
    @Entry var actionPending = false
}

/// Swaps an icon for a small spinner while its card's action is slow: same frame (no layout jump), short fade.
struct PendingIndicator: ViewModifier {
    @Environment(\.actionPending) private var pending

    func body(content: Content) -> some View {
        content
            .opacity(pending ? 0 : 1)
            .overlay {
                if pending {
                    spinner.transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: pending)
    }

    @ViewBuilder private var spinner: some View {
        #if DEBUG
        // Screenshots: a still frame – a spinning one differs on every shot.
        if case .story = GalleryLaunch.current {
            Image(systemName: "progress.indicator").foregroundStyle(.secondary)
        } else {
            ProgressView().controlSize(.small)
        }
        #else
        ProgressView().controlSize(.small)
        #endif
    }
}

extension View {
    func pendingIndicator() -> some View { modifier(PendingIndicator()) }

    /// Marks this subtree as the card for `source`: its `pendingIndicator`s show the spinner.
    func actionPending(_ source: String, store: HAStore) -> some View {
        environment(\.actionPending, store.slow.contains(source))
    }
}
