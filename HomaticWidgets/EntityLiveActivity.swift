import ActivityKit
import SwiftUI
import WidgetKit

/// "Follow in a Live Activity" (started from the app's more-info sheet): lock screen banner + Dynamic Island.
struct EntityLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: EntityActivityAttributes.self) { context in
            EntityActivityView(name: context.attributes.name, state: context.state)
                .activityBackgroundTint(nil)
                .widgetURL(DeepLink.entity(context.attributes.entityID))
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    EntityActivityIcon(state: state, size: 40)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let end = state.endDate {
                        EntityActivityCountdown(end: end)
                            .font(.title3.weight(.semibold).monospacedDigit())
                            .frame(maxWidth: 90)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.attributes.name).font(.headline).lineLimit(1)
                        Text(state.stateText).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if let p = state.progress { ProgressView(value: p).tint(Theme.accent) }
                }
            } compactLeading: {
                Image(systemName: state.symbol).foregroundStyle(state.active ? Theme.accent : .secondary)
            } compactTrailing: {
                if let end = state.endDate {
                    EntityActivityCountdown(end: end).monospacedDigit().frame(maxWidth: 52)
                } else if let p = state.progress {
                    Text("\(Int((p * 100).rounded()))%").monospacedDigit()
                } else {
                    Text(state.stateText).lineLimit(1).frame(maxWidth: 64)
                }
            } minimal: {
                Image(systemName: state.symbol).foregroundStyle(state.active ? Theme.accent : .secondary)
            }
            .widgetURL(DeepLink.entity(context.attributes.entityID))
        }
    }
}
