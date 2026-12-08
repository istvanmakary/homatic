import SwiftUI

/// The Live Activity's lock screen banner: icon, name, state, and a progress bar or countdown when the entity has one.
struct EntityActivityView: View {
    let name: String
    let state: EntityActivityAttributes.ContentState
    /// Catalog: the countdown as fixed text (a running timer would change every screenshot).
    var fixedTime = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                EntityActivityIcon(state: state, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.headline).lineLimit(1)
                    Text(state.stateText).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let end = state.endDate {
                    EntityActivityCountdown(end: end, fixedTime: fixedTime)
                        .font(.title2.weight(.semibold).monospacedDigit())
                }
            }
            if let detail = state.detail {
                Text(detail).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            if let p = state.progress {
                ProgressView(value: p).tint(Theme.accent)
            }
        }
        .padding(16)
    }
}

struct EntityActivityIcon: View {
    let state: EntityActivityAttributes.ContentState
    var size: CGFloat = 36

    var body: some View {
        let color = state.active ? Theme.accent : .secondary
        Image(systemName: state.symbol)
            .font(.system(size: size * 0.45, weight: .medium))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(Circle().fill(color.opacity(0.18)))
    }
}

struct EntityActivityCountdown: View {
    let end: Date
    var fixedTime = false

    var body: some View {
        if fixedTime {
            let left = max(0, Int(end.timeIntervalSince(.current)))
            Text(left >= 3600 ? String(format: "%d:%02d:%02d", left / 3600, left / 60 % 60, left % 60)
                              : String(format: "%d:%02d", left / 60, left % 60))
        } else {
            Text(timerInterval: Date()...max(end, Date()), countsDown: true)
                .multilineTextAlignment(.trailing)
        }
    }
}
