import SwiftUI
import UniformTypeIdentifiers

/// The music tab's gear: speaker volumes up front; sources and speaker grouping on their own sub-pages.
struct MusicSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            MusicSettingsView()
                .navigationTitle("Music settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
    }
}

struct MusicSettingsView: View {
    @Environment(HAStore.self) private var store

    var body: some View {
        let m = store.music!
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                volumes(m)
                pages(m)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(AppBackground())
        // Speakers come and go (offline, new ones in MA): ask MA again every time the settings open.
        .task(id: "\(store.epoch)|\(store.musicPlayers)") { await m.refreshPlayers() }
    }

    @ViewBuilder private func volumes(_ m: MusicModel) -> some View {
        let speakers = m.speakers.filter { $0.attributes["volume_level"]?.double != nil }
        if !speakers.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                MusicSectionHeader(title: String(localized: "Volume"))
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(speakers) { s in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(s.name).font(Typo.caption).foregroundStyle(.secondary).padding(.leading, 38)
                            VolumeRow(entity: s)
                        }
                    }
                }
                .card(padding: 14)
            }
        }
    }

    /// Everything but the volumes lives on its own sub-page.
    private func pages(_ m: MusicModel) -> some View {
        let shown = m.providers.filter { !m.hiddenSources.contains($0.id) }.count
        let groups = m.groupableSpeakers.filter { m.leader(of: $0).id == $0.id && m.groupMembers(of: $0).count > 1 }.count
        return VStack(spacing: 0) {
            NavigationLink { MusicSourcesView() } label: {
                pageRow(String(localized: "Sources"), symbol: "square.stack",
                        detail: m.providers.isEmpty ? nil : String(localized: "\(shown) of \(m.providers.count) on"))
            }
            .buttonStyle(.plain)
            Divider().padding(.leading, 42)
            NavigationLink { MusicGroupingView() } label: {
                pageRow(String(localized: "Grouping"), symbol: "hifispeaker.2",
                        detail: groups == 0 ? String(localized: "Separate") : String(localized: "\(groups) groups"))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .card(padding: 0)
    }

    private func pageRow(_ title: String, symbol: String, detail: String?) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Theme.accent).frame(width: 28)
            Text(title).font(.body)
            Spacer()
            if let detail { Text(detail).font(Typo.caption).foregroundStyle(.secondary) }
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

/// Music settings → Sources: which accounts the home page and the library show.
struct MusicSourcesView: View {
    @Environment(HAStore.self) private var store

    var body: some View {
        let m = store.music!
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("The home page and the library show these. Search always covers every source.")
                    .font(Typo.caption).foregroundStyle(.secondary)
                if m.providers.isEmpty {
                    Text("The sources can't be loaded.").font(Typo.caption).foregroundStyle(.secondary).card(padding: 14)
                } else {
                    VStack(spacing: 0) {
                        ForEach(m.providers) { p in
                            Toggle(isOn: Binding(get: { !m.hiddenSources.contains(p.id) }, set: { on in
                                Actions.selection()
                                if on { m.hiddenSources.remove(p.id) } else { m.hiddenSources.insert(p.id) }
                            })) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(p.name).font(Typo.tileName)
                                    let kind = MAItem.providerName(p.domain)
                                    if kind != p.name { Text(kind).font(Typo.caption).foregroundStyle(.secondary) }
                                }
                            }
                            .tint(Theme.accent)
                            .padding(.vertical, 8)
                            if p.id != m.providers.last?.id { Divider() }
                        }
                    }
                    .card(padding: 14)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(AppBackground())
        .navigationTitle("Sources")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Music settings → Grouping.
struct MusicGroupingView: View {
    var body: some View {
        ScrollView {
            MusicGrouping()
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
        }
        .background(AppBackground())
        .navigationTitle("Grouping")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Drag & drop grouping: one card per group (or lone speaker); drop a speaker on a card to join it there, on the
/// "ungroup" area to take it out. Only speakers MA can sync with each other take part, and a card only accepts a
/// speaker that can play with its leader.
private struct MusicGrouping: View {
    @Environment(HAStore.self) private var store
    @State private var dragging: String?
    @State private var targeted: String?

    private static let ungroupTarget = "_ungroup"

    var body: some View {
        let m = store.music!
        let speakers = m.groupableSpeakers
        let units = speakers.filter { m.leader(of: $0).id == $0.id }
        VStack(alignment: .leading, spacing: 8) {
            Text("Drag a speaker onto another to group them. Only speakers that can play together accept it.")
                .font(Typo.caption).foregroundStyle(.secondary)
            if speakers.isEmpty {
                Text("No speakers that can be grouped").font(Typo.caption).foregroundStyle(.secondary).card(padding: 14)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(units) { u in unitCard(u, m) }
                }
                if units.contains(where: { m.groupMembers(of: $0).count > 1 }) { ungroupArea(m) }
            }
            hiddenNote(m.speakers.filter { s in !speakers.contains { $0.id == s.id } })
        }
        .animation(.snappy(duration: 0.25), value: units.map { m.groupMembers(of: $0).map(\.id) })
    }

    /// Speakers MA can't sync (e.g. a plain UPnP player) are left out of the grid; say so, and name them.
    private func hiddenNote(_ left: [EntityModel]) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text("Only speakers that support grouping are shown here.")
                if !left.isEmpty { Text("Not shown: \(left.map(\.name).formatted(.list(type: .and)))") }
            }
        } icon: {
            Image(systemName: "info.circle")
        }
        .font(Typo.caption).foregroundStyle(.secondary)
        .padding(.top, 6)
    }

    private func unitCard(_ leader: EntityModel, _ m: MusicModel) -> some View {
        let members = m.groupMembers(of: leader)
        let on = targeted == leader.id
        return VStack(alignment: .leading, spacing: 6) {
            if members.count > 1 {
                Label(m.displayName(leader), systemImage: "hifispeaker.2")
                    .font(Typo.caption).foregroundStyle(Theme.accent).lineLimit(1)
            }
            ForEach(members) { chip($0) }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .card(padding: 10)
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.accent, lineWidth: on ? 2 : 0))
        .onDrop(of: [UTType.text], delegate: SpeakerDrop(id: leader.id, dragging: dragging, targeted: $targeted, accepts: { d in
            guard let s = store.existingEntity(d) else { return false }
            return m.leader(of: s).id != leader.id && m.canGroup(s, with: leader)
        }, perform: { d in
            if let s = store.existingEntity(d) { m.join(s, to: leader) }
        }))
    }

    private func chip(_ e: EntityModel) -> some View {
        HStack(spacing: 6) {
            Image(systemName: e.state == "playing" ? "hifispeaker.fill" : "hifispeaker")
                .foregroundStyle(e.state == "playing" ? Theme.accent : .secondary)
            Text(e.name).font(Typo.tileName).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Capsule().fill(.primary.opacity(0.08)))
        .contentShape(.dragPreview, Capsule())
        .onDrag {
            dragging = e.id
            return NSItemProvider(object: e.id as NSString)
        }
    }

    private func ungroupArea(_ m: MusicModel) -> some View {
        let on = targeted == Self.ungroupTarget
        return Label("Drop here to ungroup", systemImage: "rectangle.split.2x1")
            .font(Typo.caption)
            .foregroundStyle(on ? Theme.accent : .secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(on ? Theme.accent : .secondary.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
            .onDrop(of: [UTType.text], delegate: SpeakerDrop(id: Self.ungroupTarget, dragging: dragging, targeted: $targeted, accepts: { d in
                guard let s = store.existingEntity(d) else { return false }
                return m.groupMembers(of: m.leader(of: s)).count > 1
            }, perform: { d in
                if let s = store.existingEntity(d) { m.unjoin(s) }
            }))
    }
}

/// A drop target that only lights up / accepts for a speaker it can take.
private struct SpeakerDrop: DropDelegate {
    let id: String
    let dragging: String?
    @Binding var targeted: String?
    let accepts: (String) -> Bool
    let perform: (String) -> Void

    func validateDrop(info: DropInfo) -> Bool { dragging.map(accepts) ?? false }

    func dropEntered(info: DropInfo) { if validateDrop(info: info) { targeted = id } }

    func dropExited(info: DropInfo) { if targeted == id { targeted = nil } }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: validateDrop(info: info) ? .move : .forbidden)
    }

    func performDrop(info: DropInfo) -> Bool {
        targeted = nil
        guard let d = dragging, accepts(d) else { return false }
        perform(d)
        return true
    }
}
