import SwiftUI

/// Music Assistant was found: its players, and what the native Music screen does. Only in the flow with MA.
struct OnboardingMusicStep: View {
    let nav: OnboardingNav
    /// Player names.
    let players: [String]

    var body: some View {
        OnboardingPage(nav: nav, primary: "Continue", action: nav.next) {
            IconTile(symbol: "music.note", size: 52, ring: true)
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(.white, .green)
                        .offset(x: -22, y: 22)
                }
            OnboardingTitle(title: "Music Assistant found", subtitle: "Your speakers play natively from Homatic.")
            VStack(alignment: .leading, spacing: 12) {
                Text("Players found").font(Typo.header).foregroundStyle(.secondary)
                ForEach(players, id: \.self) { name in
                    HStack(spacing: 12) {
                        Image(systemName: "hifispeaker.fill").foregroundStyle(Theme.accentGradient).frame(width: 24)
                        Text(verbatim: name).font(Typo.cardTitle)
                        Spacer()
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .onboardingCard()
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                feature("books.vertical.fill", "Library")
                feature("magnifyingglass", "Search")
                feature("play.fill", "Playback")
                feature("hifispeaker.2.fill", "Grouping")
            }
        }
    }

    private func feature(_ symbol: String, _ title: LocalizedStringKey) -> some View {
        HStack(spacing: 10) {
            IconTile(symbol: symbol, size: 34)
            Text(title).font(Typo.cardTitle).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 0)
        }
        .padding(10)
        .glassBackground(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
