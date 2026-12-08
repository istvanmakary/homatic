import SwiftUI
import WidgetKit

/// Homatic's widgets: Control Center controls, home screen switches, state / lock screen widgets, Live Activity.
/// They reach Home Assistant over REST only (`HAQuickClient`), with the app's credentials from the shared Keychain
/// group and its addresses from the App Group.
@main
struct HomaticWidgetsBundle: WidgetBundle {
    var body: some Widget {
        EntityToggleControl()
        GuardedToggleControl()
        EntityActionControl()
        SwitchesWidget()
        StateWidget()
        StatesWidget()
        EntityLiveActivity()
    }
}
