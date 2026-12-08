import Foundation
import UIKit
import WidgetKit

/// Keeps the widgets current while the app runs: states of the entities on widgets / controls go to the App Group
/// cache (`WidgetStateCache`) and the widgets are asked to redraw – at most once a minute, from the app, so it
/// doesn't use the widgets' own refresh budget. Followed entities update their Live Activity at once.
@MainActor
final class WidgetSync {
    private static let minInterval: TimeInterval = 60

    private var tracked: Set<String> = []
    private var pending: Set<String> = []
    private var lastFlush = Date.distantPast
    private var flushTask: Task<Void, Never>?
    private var background: NSObjectProtocol?

    init() {
        background = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification,
                                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.flushNow() }
        }
    }

    deinit {
        if let background { NotificationCenter.default.removeObserver(background) }
    }

    /// After (re)connect: every tracked entity's fresh state goes out right away.
    func connected(_ store: HAStore) {
        tracked = WidgetStateCache.tracked()
        self.store = store
        pending = tracked
        flushNow()
    }

    private weak var store: HAStore?

    func changed(_ ids: some Sequence<String>, _ store: HAStore) {
        self.store = store
        for id in ids {
            if LiveActivities.shared.following.contains(id) { LiveActivities.shared.update(store.entity(id)) }
            if tracked.contains(id) { pending.insert(id) }
        }
        guard !pending.isEmpty, flushTask == nil else { return }
        let wait = max(0, Self.minInterval - Date().timeIntervalSince(lastFlush))
        flushTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            self?.flushNow()
        }
    }

    private func flushNow() {
        flushTask?.cancel()
        flushTask = nil
        guard let store, !pending.isEmpty else { return }
        let states = pending.compactMap { store.existingEntity($0) }.map { WidgetEntityState($0) }
        pending = []
        lastFlush = Date()
        WidgetStateCache.store(states)
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
    }

    /// Sign out.
    static func clear() {
        WidgetStateCache.clear()
        reloadAll()
        LiveActivities.shared.stopAll()
    }

    /// E.g. the Siri / widget choice changed: entities taken out show "not turned on".
    static func reloadAll() {
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
    }
}
