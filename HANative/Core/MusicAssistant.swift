import Foundation
import Observation

/// Music Assistant media types (the `media_type` of MA items / services).
enum MAMediaType: String, CaseIterable, Identifiable, Hashable {
    case artist, album, track, playlist, radio, podcast, audiobook

    var id: String { rawValue }
    /// Key in the `search` response.
    var resultKey: String { self == .radio ? "radio" : rawValue + "s" }
    var title: String {
        switch self {
        case .artist: return String(localized: "Artists")
        case .album: return String(localized: "Albums")
        case .track: return String(localized: "Tracks")
        case .playlist: return String(localized: "Playlists")
        case .radio: return String(localized: "Radio")
        case .podcast: return String(localized: "Podcasts")
        case .audiobook: return String(localized: "Audiobooks")
        }
    }
    var chip: String {
        switch self {
        case .artist: return String(localized: "Artist")
        case .album: return String(localized: "Album")
        case .track: return String(localized: "Track")
        case .playlist: return String(localized: "Playlist")
        case .radio: return String(localized: "Radio")
        case .podcast: return String(localized: "Podcast")
        case .audiobook: return String(localized: "Audiobook")
        }
    }
    var symbol: String {
        switch self {
        case .artist: return "music.mic"
        case .album: return "square.stack"
        case .track: return "music.note"
        case .playlist: return "music.note.list"
        case .radio: return "dot.radiowaves.left.and.right"
        case .podcast: return "mic"
        case .audiobook: return "book"
        }
    }
    /// MA API path segment: `music/<plural>/…`.
    var apiPlural: String { self == .radio ? "radios" : rawValue + "s" }
    /// Has children (browse_media lefúrás) instead of being played directly.
    var expands: Bool { [.artist, .album, .playlist, .podcast, .audiobook].contains(self) }
}

/// One MA media item – from `search` / `get_library` / queue items, or a `browse_media` child.
struct MAItem: Identifiable, Hashable {
    var id: String { uri }
    let uri: String
    /// Raw MA type / media class (`track`, `album`, … or `directory`).
    let type: String
    let name: String
    let subtitle: String?
    let imageURL: URL?
    var favorite = false
    /// Best available audio quality (MA API only).
    var quality: MAQuality?
    var duration: Double?
    /// MA folder path (recommendation shelves) – browsed with `music/browse`.
    var path: String?
    /// Other providers' ids of the same item (library items): (provider instance, item id).
    var mappings: [(String, String)] = []

    static func == (a: MAItem, b: MAItem) -> Bool { a.uri == b.uri && a.name == b.name }
    func hash(into h: inout Hasher) { h.combine(uri) }

    /// Where it comes from: "Tidal", "Spotify", "Library · Tidal"…
    var source: String? {
        guard let provider = ref?.provider else { return nil }
        let domains = provider == "library" ? mappings.map(\.0) : [provider]
        var names: [String] = provider == "library" ? [String(localized: "Library")] : []
        for d in domains {
            let n = Self.providerName(String(d.split(separator: "-").first ?? Substring(d)))
            if !names.contains(n) { names.append(n) }
        }
        return names.isEmpty ? nil : names.joined(separator: " · ")
    }

    private static func providerName(_ domain: String) -> String {
        switch domain {
        case "tidal": return "Tidal"
        case "spotify": return "Spotify"
        case "qobuz": return "Qobuz"
        case "deezer": return "Deezer"
        case "ytmusic": return "YouTube Music"
        case "apple_music": return "Apple Music"
        case "soundcloud": return "SoundCloud"
        case "tunein": return "TuneIn"
        case "radiobrowser": return "Radio Browser"
        case "builtin": return String(localized: "Built-in")
        case "library": return String(localized: "Library")
        default: return domain.hasPrefix("filesystem") ? String(localized: "File") : domain.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    /// `provider://type/id` → (provider, id).
    var ref: (provider: String, itemID: String)? {
        guard let r = uri.range(of: "://") else { return nil }
        let provider = String(uri[..<r.lowerBound])
        guard let id = uri[r.upperBound...].split(separator: "/", maxSplits: 1).last else { return nil }
        return (provider, String(id))
    }

    var mediaType: MAMediaType? { MAMediaType(rawValue: type) }
    var canExpand: Bool
    var canPlay: Bool

    /// MA search / library item.
    init?(ma j: JSON, image: (String?) -> URL?) {
        guard let uri = j["uri"]?.string, let type = j["media_type"]?.string else { return nil }
        self.uri = uri
        self.type = type
        let version = j["version"]?.string ?? ""
        let name = j["name"]?.string ?? uri
        self.name = version.isEmpty ? name : "\(name) (\(version))"
        let artists = (j["artists"]?.array ?? []).compactMap { $0["name"]?.string }.joined(separator: ", ")
        switch type {
        case "track": subtitle = [artists, j["album"]?["name"]?.string ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        case "album": subtitle = artists.isEmpty ? nil : artists
        case "playlist": subtitle = j["owner"]?.string
        default: subtitle = nil
        }
        imageURL = image(Self.imagePath(j) ?? j["album"].flatMap(Self.imagePath))
        favorite = j["favorite"]?.bool ?? false
        duration = j["duration"]?.double
        let maps = j["provider_mappings"]?.array ?? []
        quality = maps.filter { $0["available"]?.bool != false }.compactMap { MAQuality($0["audio_format"]) }.max()
        mappings = maps.compactMap { m in
            guard let p = m["provider_instance"]?.string, let id = m["item_id"]?.string else { return nil }
            return (p, id)
        }
        if type == "folder" {
            path = j["path"]?.string
            canExpand = path != nil
            canPlay = false
        } else {
            canExpand = MAMediaType(rawValue: type)?.expands ?? false
            canPlay = j["is_playable"]?.bool ?? true
        }
    }

    /// HA services give `image` as a URL; the MA API as an object or under `metadata.images`.
    static func imagePath(_ j: JSON) -> String? {
        if let s = j["image"]?.string { return s }
        if let o = j["image"], o["remotely_accessible"]?.bool != false, let p = o["path"]?.string { return p }
        let imgs = j["metadata"]?["images"]?.array ?? []
        return (imgs.first { $0["type"]?.string == "thumb" && $0["remotely_accessible"]?.bool != false }
                ?? imgs.first { $0["remotely_accessible"]?.bool != false })?["path"]?.string
    }

    /// `browse_media` child: tracks / albums come as "Artist - Title".
    init?(browse j: JSON, image: (String?) -> URL?) {
        guard let uri = j["media_content_id"]?.string else { return nil }
        self.uri = uri
        type = j["media_class"]?.string ?? "directory"
        let title = j["title"]?.string ?? uri
        if ["track", "album"].contains(type), let r = title.range(of: " - ") {
            name = String(title[r.upperBound...])
            subtitle = String(title[..<r.lowerBound])
        } else {
            name = title
            subtitle = nil
        }
        imageURL = image(j["thumbnail"]?.string)
        canExpand = j["can_expand"]?.bool ?? false
        canPlay = j["can_play"]?.bool ?? false
    }

    init(uri: String, type: String, name: String, subtitle: String?, imageURL: URL?) {
        self.uri = uri; self.type = type; self.name = name; self.subtitle = subtitle; self.imageURL = imageURL
        canExpand = MAMediaType(rawValue: type)?.expands ?? false
        canPlay = true
    }
}

/// Audio format of a provider mapping / stream: "FLAC 24/96", "OGG 320".
struct MAQuality: Comparable, Hashable {
    let codec: String
    let sampleRate: Int
    let bitDepth: Int
    let bitRate: Int

    private static let losslessCodecs: Set<String> = ["flac", "alac", "wav", "aiff", "dsf", "dff", "wavpack", "ape", "pcm"]

    init?(_ j: JSON?) {
        guard let j, let c = j["content_type"]?.string, c != "?", !c.isEmpty else { return nil }
        codec = c.lowercased()
        sampleRate = j["sample_rate"]?.int ?? 0
        bitDepth = j["bit_depth"]?.int ?? 0
        bitRate = j["bit_rate"]?.int ?? 0
    }

    var isLossless: Bool { Self.losslessCodecs.contains(codec) || codec.hasPrefix("pcm") }
    /// Apple's line: lossless above 48 kHz is hi-res.
    var isHiRes: Bool { isLossless && sampleRate > 48_000 }

    var label: String {
        if isLossless {
            let khz = Double(sampleRate) / 1000
            let rate = khz.rounded() == khz ? String(Int(khz)) : String(format: "%.1f", khz)
            return "\(codec.uppercased()) \(bitDepth)/\(rate)"
        }
        return bitRate > 0 ? "\(codec.uppercased()) \(bitRate)" : codec.uppercased()
    }

    private var score: Int { (isLossless ? 1_000_000_000 : 0) + bitDepth * 1_000_000 + sampleRate + bitRate }
    static func < (a: MAQuality, b: MAQuality) -> Bool { a.score < b.score }
}

struct MAQueue {
    struct Item: Identifiable {
        let id: String
        let item: MAItem?
        let name: String
        let duration: Double?
        let imageURL: URL?
    }
    var items: [Item] = []
    var currentIndex: Int?
    var total = 0
    /// What's actually streamed now (`stream_details`).
    var streamQuality: MAQuality?
}

enum MAEnqueue: String { case play, replace, next, add }

/// Music Assistant: its own API through HA ingress when reachable (quality, recommendations, hidden players),
/// HA services otherwise. Playback always goes through HA services on the chosen `media_player`.
@Observable
@MainActor
final class MusicModel {
    @ObservationIgnored unowned let store: HAStore
    @ObservationIgnored let api: MAClient
    /// Selected (target) player; empty → best guess.
    var selectedID: String { didSet { UserDefaults.standard.set(selectedID, forKey: "music_player") } }
    private(set) var recentSearches: [String]
    /// MA players by player id (`players/all`), and HA entity → MA player id (registry unique id).
    private(set) var maPlayers: [String: JSON] = [:]
    @ObservationIgnored private var playerIDs: [String: String] = [:]
    @ObservationIgnored private var apiFailedAt: Date?

    init(store: HAStore) {
        self.store = store
        api = MAClient(connection: store.connection)
        selectedID = UserDefaults.standard.string(forKey: "music_player") ?? ""
        recentSearches = UserDefaults.standard.stringArray(forKey: "music_recent_searches") ?? []
    }

    /// HA reconnected (maybe over another route): a new ingress socket next time.
    func reset(addonSlug: String?) {
        api.addonSlug = addonSlug
        api.reset()
        apiFailedAt = nil
    }

    /// MA API call; nil when it isn't reachable (then the caller falls back to HA services). Retries after a minute.
    private func viaAPI<T>(_ f: () async throws -> T) async -> T? {
        if let t = apiFailedAt, Date().timeIntervalSince(t) < 60 { return nil }
        do { return try await f() } catch {
            if !(error is CancellationError) { print("MA API: \(error)"); apiFailedAt = Date() }
            return nil
        }
    }

    // MARK: - Players

    /// MA players shown in the app, by name – without the ones MA hides (unavailable, synced, disabled…).
    var players: [EntityModel] {
        store.musicPlayers.compactMap { store.existingEntity($0) }
            .filter { !isHidden($0) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func isHidden(_ e: EntityModel) -> Bool {
        if e.isUnavailable { return true }
        guard !maPlayers.isEmpty else { return false }
        // Not an MA player (e.g. a leftover dashboard cast entity of the integration).
        guard let pid = playerIDs[e.id], let p = maPlayers[pid] else { return true }
        let rules = Set((p["hide_player_in_ui"]?.array ?? []).compactMap(\.string))
        if p["enabled"]?.bool == false || p["hide_in_ui"]?.bool == true || rules.contains("always") { return true }
        if rules.contains("when_synced"), let s = p["synced_to"], !s.isNull { return true }
        if rules.contains("when_group_active"), let g = p["active_group"], !g.isNull { return true }
        return false
    }

    /// The saved player if it's still there, else one that's playing, else the first available.
    var player: EntityModel? {
        let list = players
        if let p = list.first(where: { $0.id == selectedID }) { return p }
        if let p = store.existingEntity(selectedID), !p.isUnavailable, store.musicPlayers.contains(p.id) { return p }
        return list.first { $0.state == "playing" } ?? list.first
    }

    /// MA's player list + which HA entity is which player.
    func refreshPlayers() async {
        if playerIDs.isEmpty, !store.musicPlayers.isEmpty,
           let r = try? await store.connection.command(["type": "config/entity_registry/get_entries",
                                                         "entity_ids": .array(store.musicPlayers.map { .string($0) })]) {
            for (id, e) in r.object ?? [:] { if let u = e["unique_id"]?.string { playerIDs[id] = u } }
        }
        if let list = await viaAPI({ try await api.command("players/all") })?.array {
            maPlayers = Dictionary(list.compactMap { p in p["player_id"]?.string.map { ($0, p) } }, uniquingKeysWith: { a, _ in a })
        }
    }

    func image(_ s: String?) -> URL? {
        guard let s, !s.isEmpty else { return nil }
        if s.hasPrefix("http") { return URL(string: s) }
        if s.hasPrefix("/") { return store.connection.absolute(s) }
        return nil
    }

    private var entry: JSON {
        get throws {
            guard let id = store.musicEntryID else { throw HAError.server(String(localized: "Music Assistant is unavailable")) }
            return .string(id)
        }
    }

    private func items(_ j: JSON?) -> [MAItem] { (j?.array ?? []).compactMap { MAItem(ma: $0, image: image) } }

    // MARK: - Browsing

    func search(_ query: String, types: [MAMediaType], libraryOnly: Bool, limit: Int) async throws -> [MAMediaType: [MAItem]] {
        let args: [String: JSON] = ["media_types": .array(types.map { .string($0.rawValue) }),
                                    "limit": .number(Double(limit)), "library_only": .bool(libraryOnly)]
        let r: JSON
        if let a = await viaAPI({ try await api.command("music/search", args.merging(["search_query": .string(query)]) { $1 }) }) {
            r = a
        } else {
            r = try await store.connection.callServiceResponse("music_assistant", "search", data: args.merging(
                ["config_entry_id": try entry, "name": .string(query), "media_type": args["media_types"]!]) { $1 }
                .filter { $0.key != "media_types" })
        }
        var out: [MAMediaType: [MAItem]] = [:]
        for t in types { out[t] = items(r[t.resultKey]) }
        return out
    }

    func library(_ type: MAMediaType, favorite: Bool? = nil, orderBy: String? = nil, search: String? = nil,
                 limit: Int = 50, offset: Int = 0) async throws -> [MAItem] {
        var data: [String: JSON] = ["limit": .number(Double(limit)), "offset": .number(Double(offset))]
        if let favorite { data["favorite"] = .bool(favorite) }
        if let orderBy { data["order_by"] = .string(orderBy) }
        if let search, !search.isEmpty { data["search"] = .string(search) }
        if let r = await viaAPI({ try await api.command("music/\(type.apiPlural)/library_items", data) }) { return items(r) }
        data["config_entry_id"] = try entry
        data["media_type"] = .string(type.rawValue)
        let r = try await store.connection.callServiceResponse("music_assistant", "get_library", data: data)
        return items(r["items"])
    }

    /// Children of an album / playlist / podcast / folder.
    func children(of item: MAItem) async throws -> [MAItem] {
        if let r = await viaAPI({ try await apiChildren(item) }) { return r }
        guard let p = player ?? store.musicPlayers.first.flatMap(store.existingEntity) else {
            throw HAError.server(String(localized: "No Music Assistant player"))
        }
        let r = try await store.connection.browseMedia(entityID: p.id, id: item.uri, type: item.type)
        return (r["children"]?.array ?? []).compactMap { MAItem(browse: $0, image: image) }
    }

    private func apiChildren(_ item: MAItem) async throws -> [MAItem] {
        if let path = item.path {
            return items(try await api.command("music/browse", ["path": .string(path)])).filter { $0.name != ".." }
        }
        guard let ref = item.ref else { return [] }
        let args: [String: JSON] = ["item_id": .string(ref.itemID), "provider_instance_id_or_domain": .string(ref.provider)]
        switch item.mediaType {
        case .album: return items(try await api.command("music/albums/album_tracks", args.merging(["in_library_only": false]) { $1 }))
        case .playlist: return items(try await api.command("music/playlists/playlist_tracks", args))
        case .podcast: return items(try await api.command("music/podcasts/podcast_episodes", args))
        case .audiobook: return []
        default: throw HAError.server(String(localized: "Can't be expanded"))
        }
    }

    /// Artist page: tracks and albums – from the library entry and the streaming providers it maps to.
    func artist(_ item: MAItem) async -> (tracks: [MAItem], albums: [MAItem]) {
        if let r = await viaAPI({ try await apiArtist(item) }) { return r }
        // HA services: albums through the media browser, tracks by name.
        var albums = (try? await children(of: item))?.filter(\.canExpand) ?? []
        let r = try? await search(item.name, types: albums.isEmpty ? [.track, .album] : [.track], libraryOnly: false, limit: 25)
        let byArtist: (MAItem) -> Bool = { ($0.subtitle ?? "").localizedCaseInsensitiveContains(item.name) }
        if albums.isEmpty { albums = (r?[.album] ?? []).filter(byArtist) }
        return ((r?[.track] ?? []).filter(byArtist), albums)
    }

    private func apiArtist(_ item: MAItem) async throws -> (tracks: [MAItem], albums: [MAItem]) {
        var refs: [(String, String)] = item.ref.map { [($0.provider, $0.itemID)] } ?? []
        refs += item.mappings.filter { m in !refs.contains { $0 == m } }
        var tracks: [MAItem] = [], albums: [MAItem] = []
        for (provider, id) in refs.prefix(3) {
            let args: [String: JSON] = ["item_id": .string(id), "provider_instance_id_or_domain": .string(provider), "in_library_only": false]
            async let t = api.command("music/artists/artist_tracks", args)
            async let a = api.command("music/artists/artist_albums", args)
            let (tj, aj) = try await (t, a)
            if tracks.count < 10 { tracks += items(tj).filter { n in !tracks.contains { $0.name == n.name } } }
            albums += items(aj).filter { n in !albums.contains { $0.name.caseInsensitiveCompare(n.name) == .orderedSame } }
        }
        return (tracks, albums)
    }

    /// Streaming providers' recommendation shelves (Tidal mixes, "Because you listened…", new albums…).
    func recommendations() async -> [(title: String, items: [MAItem])] {
        guard let folders = await viaAPI({ try await api.command("music/recommendations") })?.array else { return [] }
        let providers = Array(Set(folders.compactMap { $0["provider"]?.string }
            .filter { $0 != "recommendations" && $0 != "musicbrainz" && $0 != "library" })).sorted()
        var shelves: [(String, [MAItem])] = []
        for p in providers {
            guard let list = await viaAPI({ try await api.command("music/browse", ["path": .string("\(p)://recommendations")]) })?.array
            else { continue }
            let subfolders = items(.array(list)).filter { $0.path != nil && $0.name != ".." }
            let loaded = await withTaskGroup(of: (Int, [MAItem]).self) { g in
                for (i, f) in subfolders.enumerated() {
                    g.addTask { @MainActor in (i, (try? await self.apiChildren(f)) ?? []) }
                }
                var out: [(Int, [MAItem])] = []
                for await r in g { out.append(r) }
                return out.sorted { $0.0 < $1.0 }
            }
            for (i, list) in loaded where !list.isEmpty { shelves.append((subfolders[i].name, list)) }
        }
        // Personal mixes first.
        return shelves.enumerated().sorted { a, b in
            let ma = a.element.0.localizedCaseInsensitiveContains("mix"), mb = b.element.0.localizedCaseInsensitiveContains("mix")
            return ma != mb ? ma : a.offset < b.offset
        }.map { (title: $0.element.0, items: $0.element.1) }
    }

    func queue(limit: Int = 50) async throws -> MAQueue {
        guard let p = player else { return MAQueue() }
        // Ask from the current item on; get_queue answers per player id.
        let first = try await store.connection.callServiceResponse("music_assistant", "get_queue", entityID: p.id, data: ["limit": 1])
        let current = first[p.id]?["current_index"]?.int ?? 0
        let r = try await store.connection.callServiceResponse("music_assistant", "get_queue", entityID: p.id,
                                                               data: ["limit": .number(Double(limit)), "offset": .number(Double(current))])
        let q = r[p.id] ?? .null
        let raw = q["queue_items"]?.array ?? []
        // HA leaves `image` null on tracks MA hasn't loaded yet; MA's own API has it on the queue item.
        var images: [String: URL] = [:]
        if raw.contains(where: { $0["media_item"].flatMap { MAItem(ma: $0, image: image) }?.imageURL == nil }),
           let qid = playerIDs[p.id],
           let list = await viaAPI({ try await api.command("player_queues/items", ["queue_id": .string(qid), "limit": .number(Double(limit)),
                                                                                    "offset": .number(Double(current))]) })?.array {
            for j in list {
                if let id = j["queue_item_id"]?.string, let u = image(MAItem.imagePath(j)) { images[id] = u }
            }
        }
        let items = raw.enumerated().map { i, j in
            let id = j["queue_item_id"]?.string ?? "\(i)"
            let item = j["media_item"].flatMap { MAItem(ma: $0, image: self.image) }
            return MAQueue.Item(id: id, item: item, name: j["name"]?.string ?? "", duration: j["duration"]?.double,
                                imageURL: item?.imageURL ?? images[id])
        }
        return MAQueue(items: items, currentIndex: q["current_index"]?.int.map { $0 - current }, total: q["items"]?.int ?? items.count,
                       streamQuality: MAQuality(q["current_item"]?["stream_details"]?["audio_format"] ?? q["current_item"]?["stream_details"]))
    }

    // MARK: - Playback

    /// `startItem`: play an album / playlist from this track on.
    func play(_ item: MAItem, enqueue: MAEnqueue = .play, radio: Bool = false, shuffle: Bool? = nil, startItem: String? = nil) {
        guard let p = player else { return }
        var data: [String: JSON] = ["media_id": .string(item.uri), "enqueue": .string(enqueue.rawValue)]
        if let t = item.mediaType { data["media_type"] = .string(t.rawValue) }
        if radio { data["radio_mode"] = true }
        if let shuffle { data["shuffle"] = .bool(shuffle) }
        if let startItem { data["start_item"] = .string(startItem) }
        Actions.haptic()
        store.callService("music_assistant", "play_media", entityID: p.id, data: data)
    }

    func control(_ service: String, data: [String: JSON] = [:], on id: String? = nil) {
        guard let id = id ?? player?.id else { return }
        store.callService("media_player", service, entityID: id, data: data)
    }

    func favouriteCurrent() {
        guard let p = player, let b = store.musicFavouriteButton[p.id] else { return }
        Actions.haptic()
        store.callService("button", "press", entityID: b)
    }

    func rememberSearch(_ q: String) {
        let q = q.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        recentSearches = Array(([q] + recentSearches.filter { $0.caseInsensitiveCompare(q) != .orderedSame }).prefix(10))
        UserDefaults.standard.set(recentSearches, forKey: "music_recent_searches")
    }

    func clearRecentSearches() {
        recentSearches = []
        UserDefaults.standard.removeObject(forKey: "music_recent_searches")
    }
}
