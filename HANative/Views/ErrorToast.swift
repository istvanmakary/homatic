import SwiftUI
import UIKit

/// Failed-action snackbar: a glass capsule at the bottom, gone after 4 s or a swipe down. One at a time (`HAStore.toast`).
struct ErrorToast: View {
    let error: ActionError
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text("Couldn't run: \(error.title)")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(error.message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
        .frame(maxWidth: 500)
        .glassBackground(Capsule())
        .contentShape(Capsule())
        .gesture(DragGesture(minimumDistance: 8).onEnded { v in
            if v.translation.height > 12 { dismiss() }
        })
        .onTapGesture(perform: dismiss)
        .task(id: error.id) {
            guard error.autoDismiss else { return }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled { dismiss() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
    }
}

/// Shows `store.toast` in a window of its own above the app's – so above sheets and alerts too.
private struct ErrorToastHost: ViewModifier {
    let store: HAStore
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .onAppear { ToastWindow.shared.show(store, scheme: scheme) }
            .onChange(of: scheme) { _, s in ToastWindow.shared.show(store, scheme: s) }
            .onDisappear { ToastWindow.shared.hide(store) }
    }
}

extension View {
    func errorToast(_ store: HAStore) -> some View { modifier(ErrorToastHost(store: store)) }
}

@MainActor
private final class ToastWindow {
    static let shared = ToastWindow()
    private var window: PassthroughWindow?
    private weak var store: HAStore?

    func show(_ store: HAStore, scheme: ColorScheme) {
        self.store = store
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let w = window ?? PassthroughWindow(windowScene: scene)
        w.windowLevel = .alert + 1
        w.backgroundColor = .clear
        w.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
        let host = UIHostingController(rootView: ToastLayer(store: store) { [weak w] in w?.hitRect = $0 })
        host.view.backgroundColor = .clear
        w.rootViewController = host
        w.isHidden = false
        window = w
    }

    func hide(_ store: HAStore) {
        guard self.store === store else { return }
        window?.isHidden = true
        window = nil
    }
}

/// Touches go through, except on the toast itself.
private final class PassthroughWindow: UIWindow {
    var hitRect = CGRect.zero

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        hitRect.contains(point)
    }
}

private struct ToastLayer: View {
    let store: HAStore
    let onFrame: (CGRect) -> Void

    var body: some View {
        VStack {
            Spacer()
            if let e = store.toast {
                ErrorToast(error: e) { if store.toast?.id == e.id { store.toast = nil } }
                    .id(e.id)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onFrame($0) }
                    .onDisappear { if store.toast == nil { onFrame(.zero) } }
            }
        }
        // Clears the floating tab bar.
        .padding(.horizontal, 16).padding(.bottom, 64)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.spring(duration: 0.35), value: store.toast?.id)
        .fontDesign(.rounded)
    }
}
