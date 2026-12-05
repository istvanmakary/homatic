#if DEBUG
import SwiftUI

/// Xcode canvas: every story of a group, every variant, dark.
struct StoryGroupPreview: View {
    let group: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Stories.all.filter { $0.group.hasPrefix(group) }) { s in
                    ForEach(s.variants) { v in StoryPreviewItem(story: s, variant: v) }
                }
            }
            .padding(8)
        }
        .background(Color.black)
        .preferredColorScheme(.dark)
    }
}

private struct StoryPreviewItem: View {
    let story: Story
    let variant: Story.Variant
    @State private var store: HAStore

    init(story: Story, variant: Story.Variant) {
        self.story = story
        self.variant = variant
        _store = State(initialValue: HAStore(mock: story.mock(variant)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(story.variants.count > 1 ? "\(story.title) · \(variant.name)" : story.title)
                .font(.caption2.monospaced()).foregroundStyle(.secondary)
            StoryCanvas(story: story, width: story.widths[0], scheme: .dark)
        }
        .storyHost(store: store, config: story.config)
        .task { store.start() }
    }
}

#Preview("Tile") { StoryGroupPreview(group: "Tile") }
#Preview("Mushroom") { StoryGroupPreview(group: "Mushroom") }
#Preview("Kártyák") { StoryGroupPreview(group: "Kártyák") }
#Preview("Elrendezés") { StoryGroupPreview(group: "Elrendezés") }
#Preview("Láthatóság") { StoryGroupPreview(group: "Láthatóság") }
#Preview("Sablonok") { StoryGroupPreview(group: "Sablonok") }
#Preview("Grafikonok") { StoryGroupPreview(group: "Grafikonok") }
#Preview("Egyéb") { StoryGroupPreview(group: "Egyéb") }
#Preview("Valós dashboardok") { StoryGroupPreview(group: "Dashboard:") }
#Preview("Katalógus") { GalleryScreen() }
#endif
