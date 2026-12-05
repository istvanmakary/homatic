import SwiftUI

/// "Most szól": cover, progress + seek, transport, volume, favourite, player choice, speakers (grouping), queue.
/// Half height (`expanded` false): no big cover – a small one next to the title, the controls are what matters.
struct NowPlayingSheet: View {
    var expanded = true
    @Environment(HAStore.self) private var store
    @State private var queue = MAQueue()
    @State private var seekValue: Double?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let p = store.music.player {
                    VStack(spacing: expanded ? 20 : 16) {
                        if expanded {
                            cover(p, size: nil)
                                .frame(maxWidth: 340)
                                .shadow(color: .black.opacity(0.35), radius: 20, y: 10)
                                .padding(.top, 8)
                                .transition(.scale(scale: 0.6, anchor: .topLeading).combined(with: .opacity))
                        }
                        titles(p)
                        progress(p)
                        transport(p)
                        VolumeRow(entity: p)
                        speakers(p)
                        queueSection
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                    .animation(.snappy(duration: 0.3), value: expanded)
                } else {
                    ContentUnavailableView("No player", systemImage: "hifispeaker.slash")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            // The stack paints an opaque background of its own; let the sheet's blur through.
            .containerBackground(.clear, for: .navigation)
            .toolbar {
                ToolbarItem(placement: .principal) { MusicPlayerTitle() }
            }
        }
        .task(id: "\(store.music.player?.id ?? "")|\(store.music.player?.attributes["media_content_id"]?.string ?? "")") {
            queue = (try? await store.music.queue()) ?? MAQueue()
        }
    }

    private func cover(_ p: EntityModel, size: CGFloat?) -> some View {
        Artwork(url: p.mediaPictureURL.flatMap { store.connection.absolute($0) }, symbol: "music.note", size: size,
                corner: size == nil ? 18 : 10)
    }

    private func titles(_ p: EntityModel) -> some View {
        HStack(alignment: .center, spacing: 12) {
            if !expanded {
                cover(p, size: 64).transition(.opacity)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(p.attributes["media_title"]?.string ?? String(localized: "Nothing playing")).font(.title3.weight(.bold)).lineLimit(2)
                if let a = p.attributes["media_artist"]?.string { Text(a).font(.body).foregroundStyle(Theme.accent).lineLimit(1) }
                if let al = p.attributes["media_album_name"]?.string { Text(al).font(Typo.caption).foregroundStyle(.secondary).lineLimit(1) }
                if let q = queue.streamQuality, p.hasMedia { QualityBadge(quality: q).padding(.top, 2) }
            }
            Spacer()
            if store.musicFavouriteButton[p.id] != nil, p.hasMedia {
                Button { store.music.favouriteCurrent() } label: {
                    Image(systemName: "heart").font(.title2).foregroundStyle(.pink)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add to favorites")
            }
        }
    }

    @ViewBuilder private func progress(_ p: EntityModel) -> some View {
        if let duration = p.attributes["media_duration"]?.double, duration > 0 {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let pos = seekValue ?? MediaClock.position(p, at: ctx.date) ?? 0
                VStack(spacing: 2) {
                    Slider(value: Binding(get: { min(pos, duration) }, set: { seekValue = $0 }), in: 0...duration) { editing in
                        if !editing, let v = seekValue {
                            store.music.control("media_seek", data: ["seek_position": .number(v.rounded())], on: p.id)
                            Task { try? await Task.sleep(nanoseconds: 1_500_000_000); seekValue = nil }
                        }
                    }
                    .tint(.primary.opacity(0.8))
                    HStack {
                        Text(MediaClock.format(pos))
                        Spacer()
                        Text(verbatim: "-" + MediaClock.format(duration - pos))
                    }
                    .font(Typo.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func transport(_ p: EntityModel) -> some View {
        let shuffle = p.attributes["shuffle"]?.bool ?? false
        let repeatMode = p.attributes["repeat"]?.string ?? "off"
        return HStack {
            Button { store.music.control("shuffle_set", data: ["shuffle": .bool(!shuffle)], on: p.id) } label: {
                Image(systemName: "shuffle").font(.title3).foregroundStyle(shuffle ? Theme.accent : .secondary)
            }
            Spacer()
            Button { store.music.control("media_previous_track", on: p.id) } label: { Image(systemName: "backward.fill").font(.title) }
            Spacer()
            Button { Actions.haptic(); store.music.control("media_play_pause", on: p.id) } label: {
                Image(systemName: p.state == "playing" ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 64)).contentTransition(.symbolEffect(.replace))
            }
            Spacer()
            Button { store.music.control("media_next_track", on: p.id) } label: { Image(systemName: "forward.fill").font(.title) }
            Spacer()
            Button {
                let next = ["off": "all", "all": "one"][repeatMode] ?? "off"
                store.music.control("repeat_set", data: ["repeat": .string(next)], on: p.id)
            } label: {
                Image(systemName: repeatMode == "one" ? "repeat.1" : "repeat").font(.title3)
                    .foregroundStyle(repeatMode == "off" ? .secondary : Theme.accent)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .disabled(p.isUnavailable)
    }

    /// Other MA players this one can group with – a switch joins them to it.
    @ViewBuilder private func speakers(_ p: EntityModel) -> some View {
        let others = SpeakerRow.supportsGrouping(p)
            ? store.music.players.filter { $0.id != p.id && SpeakerRow.supportsGrouping($0) } : []
        if !others.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                MusicSectionHeader(title: String(localized: "Speakers"))
                ForEach(others) { o in
                    SpeakerRow(leader: p, speaker: o)
                    if o.id != others.last?.id { Divider() }
                }
            }
            .card(padding: 14)
        }
    }

    @ViewBuilder private var queueSection: some View {
        let upcoming = Array(queue.items.dropFirst((queue.currentIndex ?? 0) + 1))
        if !upcoming.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                MusicSectionHeader(title: String(localized: "Up next")) {
                    if queue.total > 0 { Text("\(queue.total) tracks in queue").foregroundStyle(.secondary) }
                }
                .padding(.bottom, 4)
                ForEach(upcoming.prefix(30)) { q in
                    HStack(spacing: 12) {
                        Artwork(url: q.imageURL, size: 40)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(q.item?.name ?? q.name).font(Typo.tileName).lineLimit(1)
                            if let s = q.item?.subtitle { Text(s).font(Typo.caption).foregroundStyle(.secondary).lineLimit(1) }
                        }
                        Spacer()
                        if let d = q.duration { Text(MediaClock.format(d)).font(Typo.caption.monospacedDigit()).foregroundStyle(.secondary) }
                    }
                    .padding(.vertical, 5)
                }
            }
        }
    }
}

private struct SpeakerRow: View {
    let leader: EntityModel
    let speaker: EntityModel
    @Environment(HAStore.self) private var store

    private static let groupingFeature = 524_288

    static func supportsGrouping(_ e: EntityModel) -> Bool {
        (e.attributes["supported_features"]?.int ?? 0) & groupingFeature != 0
    }

    var body: some View {
        let members = (leader.attributes["group_members"]?.array ?? []).compactMap(\.string)
        let joined = members.contains(speaker.id)
        Toggle(isOn: Binding(get: { joined }, set: { on in
            Actions.haptic()
            if on {
                store.callService("media_player", "join", entityID: leader.id, data: ["group_members": .array([.string(speaker.id)])])
            } else {
                store.callService("media_player", "unjoin", entityID: speaker.id)
            }
        })) {
            HStack {
                Image(systemName: speaker.state == "playing" ? "hifispeaker.fill" : "hifispeaker")
                    .foregroundStyle(joined || speaker.state == "playing" ? Theme.accent : .secondary)
                VStack(alignment: .leading, spacing: 0) {
                    Text(speaker.name).font(Typo.tileName)
                    if speaker.state == "playing", !joined, let t = speaker.attributes["media_title"]?.string {
                        Text(t).font(Typo.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
        }
    }
}

/// Volume: the dashboard's slider (drag, tap → +/-) + mute.
struct VolumeRow: View {
    let entity: EntityModel
    @Environment(HAStore.self) private var store
    @State private var model = SliderModel()

    private static let spec = SliderSpec(["type": "media-player-volume-slider"])!

    var body: some View {
        if entity.attributes["volume_level"]?.double != nil {
            let muted = entity.attributes["is_volume_muted"]?.bool ?? false
            HStack(spacing: 10) {
                Button {
                    store.callService("media_player", "volume_mute", entityID: entity.id, data: ["is_volume_muted": .bool(!muted)])
                } label: {
                    Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .foregroundStyle(muted ? .orange : .secondary)
                        .frame(width: 28, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(muted ? String(localized: "Unmute") : String(localized: "Mute"))
                FeatureSlider(entity: entity, spec: Self.spec, color: Theme.accent, model: model)
            }
        }
    }
}
