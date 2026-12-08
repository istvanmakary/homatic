#if DEBUG
import SwiftUI

/// The Profile tab or one of its pages as a catalog case. Appearance / language read the app's own settings.
struct ProfileStory {
    enum Screen {
        case main, appearance, language, server, notifications
    }

    let screen: Screen
    var height: CGFloat = 844

    static let stories: [Story] = [
        Story(group: "Profil", title: "Főoldal", config: [:], variants: [Story.Variant(name: "alap", states: [:])],
              kind: .profile(ProfileStory(screen: .main))),
        Story(group: "Profil", title: "Megjelenés", config: [:], variants: [Story.Variant(name: "alap", states: [:])],
              kind: .profile(ProfileStory(screen: .appearance, height: 400))),
        Story(group: "Profil", title: "Nyelv", config: [:], variants: [Story.Variant(name: "alap", states: [:])],
              kind: .profile(ProfileStory(screen: .language, height: 400))),
        Story(group: "Profil", title: "Szerver", config: [:], variants: [Story.Variant(name: "alap", states: [:])],
              kind: .profile(ProfileStory(screen: .server))),
        Story(group: "Profil", title: "Értesítések", config: [:], variants: [Story.Variant(name: "alap", states: [:])],
              kind: .profile(ProfileStory(screen: .notifications, height: 400))),
        Story(group: "Betöltés", title: "Betöltés", config: [:], variants: [Story.Variant(name: "alap", states: [:])],
              kind: .loading(height: 500)),
    ]

    static let others = [
        DashboardInfo(urlPath: "energia", title: "Energia", icon: "mdi:lightning-bolt"),
        DashboardInfo(urlPath: "kert", title: "Kert", icon: "mdi:flower"),
    ]
}

struct ProfileStoryScreen: View {
    let story: ProfileStory

    var body: some View {
        NavigationStack {
            switch story.screen {
            case .main:
                ProfileView(others: ProfileStory.others, onSignOut: {})
                    .scrollContentBackground(.hidden)
                    .background(AppBackground())
            case .appearance: AppearanceSettingsView()
            case .language: LanguageSettingsView()
            case .server: ServerSettingsView()
            case .notifications: NotificationSettingsView()
            }
        }
    }
}
#endif
