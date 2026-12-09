#if DEBUG
import SwiftUI

/// A music screen as a catalog case: what to show, which player is picked, which sources are switched off.
struct MusicStory {
    enum Screen {
        case home(query: String = "")
        case settings
        case sources
        case grouping
        case nowPlaying(volumeExpanded: Bool)
    }

    let screen: Screen
    var selected = "media_player.nappali"
    var hidden: Set<String> = []
    var height: CGFloat = 844
}

/// The screen of a music story, as the app shows it.
struct MusicStoryScreen: View {
    let screen: MusicStory.Screen
    @Environment(HAStore.self) private var store

    var body: some View {
        switch screen {
        case .home(let q): NavigationStack { MusicScreen(query: q) }
        case .settings: MusicSettingsSheet()
        // In the app the settings page has loaded the sources by the time this opens.
        case .sources: NavigationStack { MusicSourcesView() }.task { await store.music?.refreshPlayers() }
        case .grouping: NavigationStack { MusicGroupingView() }
        case .nowPlaying(let volumeExpanded): NowPlayingSheet(expanded: true, volumeExpanded: volumeExpanded)
        }
    }
}

/// Speakers, accounts and a small library behind the music stories (HA states + Music Assistant API answers).
@MainActor
enum MusicMock {
    static let speakers: [(entity: String, player: String, name: String)] = [
        ("media_player.nappali", "RINCON_N", "Nappali"), ("media_player.konyha", "RINCON_K", "Konyha"),
        ("media_player.terasz", "RINCON_T", "Terasz"), ("media_player.szauna", "RINCON_S", "Szauna"),
        ("media_player.furdo", "RINCON_F", "Fürdő"),
    ]
    /// Plays with MA but can't sync with the others – in the volume list, not in grouping.
    static let hifi = (entity: "media_player.hifi", player: "up_hifi", name: "Hifi")

    static let registry: [JSON] = (speakers.map(\.entity) + [hifi.entity]).map { ["ei": .string($0), "pl": "music_assistant", "di": .string("dev-" + $0)] }

    // MARK: States

    /// `groups`: leader first; `playing`: the one with music on.
    static func states(groups: [[String]] = [], playing: String = "media_player.nappali") -> [String: JSON] {
        let volumes: [String: Double] = ["media_player.nappali": 0.32, "media_player.konyha": 0.24, "media_player.terasz": 0.45,
                                         "media_player.szauna": 0.18, "media_player.furdo": 0.3, "media_player.hifi": 0.4]
        var out: [String: JSON] = [:]
        for (id, name) in speakers.map({ ($0.entity, $0.name) }) + [(hifi.entity, hifi.name)] {
            let group = groups.first { $0.contains(id) } ?? []
            let on = id == playing || group.first == playing
            var a: [String: JSON] = ["friendly_name": .string(name), "volume_level": .number(volumes[id] ?? 0.3), "is_volume_muted": false,
                                     "supported_features": id == hifi.entity ? 7_796_287 : 8_322_623,
                                     "group_members": .array(group.map { .string($0) })]
            if on {
                a["media_title"] = "Get Lucky"
                a["media_artist"] = "Daft Punk"
                a["media_album_name"] = "Random Access Memories"
                a["media_duration"] = 369
                a["media_position"] = 84
                a["shuffle"] = false
                a["repeat"] = "off"
            }
            out[id] = st(on ? "playing" : "idle", a)
        }
        return out
    }

    // MARK: Music Assistant API

    static let providers: [JSON] = [
        ["instance_id": "spotify--bence", "domain": "spotify", "name": "Bence Spotify", "type": "music"],
        ["instance_id": "spotify--anna", "domain": "spotify", "name": "Anna Spotify", "type": "music"],
        ["instance_id": "tidal--bence", "domain": "tidal", "name": "Bence Tidal", "type": "music"],
        ["instance_id": "sonos", "domain": "sonos", "name": "Sonos", "type": "player"],
    ]

    static var players: [JSON] {
        let ids = speakers.map(\.player)
        return speakers.map { s in
            ["player_id": .string(s.player), "provider": "sonos", "type": "player", "name": .string(s.name), "enabled": true,
             "hide_player_in_ui": ["when_unavailable", "when_synced"],
             "can_group_with": .array(ids.filter { $0 != s.player }.map { .string($0) })]
        } + [["player_id": .string(hifi.player), "provider": "universal_player", "type": "player", "name": .string(hifi.name),
              "enabled": true, "can_group_with": []]]
    }

    private static func format(_ source: String) -> JSON {
        source.hasPrefix("tidal") ? ["content_type": "flac", "sample_rate": 96000, "bit_depth": 24]
            : ["content_type": "ogg", "sample_rate": 44100, "bit_depth": 16, "bit_rate": 320]
    }

    /// A library item (`library://…`) in the given provider instances.
    static func item(_ type: String, _ id: String, _ name: String, artist: String? = nil, album: String? = nil, owner: String? = nil,
                     favorite: Bool = false, in sources: [String]) -> JSON {
        var o: [String: JSON] = ["uri": .string("library://\(type)/\(id)"), "media_type": .string(type), "name": .string(name),
                                 "favorite": .bool(favorite),
                                 "provider_mappings": .array(sources.map { ["provider_instance": .string($0), "item_id": .string("\($0)-\(id)"),
                                                                            "available": true, "audio_format": format($0)] })]
        if let artist { o["artists"] = [["name": .string(artist)]] }
        if let album { o["album"] = ["name": .string(album)] }
        if let owner { o["owner"] = .string(owner) }
        if type == "track" { o["duration"] = 245 }
        return .object(o)
    }

    /// An item straight from one provider (search results, mixes).
    static func providerItem(_ type: String, _ source: String, _ id: String, _ name: String, artist: String? = nil) -> JSON {
        var o: [String: JSON] = ["uri": .string("\(source)://\(type)/\(id)"), "media_type": .string(type), "name": .string(name),
                                 "provider_mappings": [["provider_instance": .string(source), "item_id": .string(id), "available": true,
                                                        "audio_format": format(source)]]]
        if let artist { o["artists"] = [["name": .string(artist)]] }
        return .object(o)
    }

    static let albums: [JSON] = [
        item("album", "ram", "Random Access Memories", artist: "Daft Punk", favorite: true, in: ["tidal--bence", "spotify--bence"]),
        item("album", "rumours", "Rumours", artist: "Fleetwood Mac", favorite: true, in: ["spotify--anna", "spotify--bence"]),
        item("album", "folklore", "folklore", artist: "Taylor Swift", favorite: true, in: ["spotify--anna"]),
        item("album", "kob", "Kind of Blue", artist: "Miles Davis", favorite: true, in: ["tidal--bence"]),
        item("album", "abbey", "Abbey Road", artist: "The Beatles", in: ["spotify--anna"]),
    ]

    static let playlists: [JSON] = [
        item("playlist", "liked-bence", "Liked Songs Bence", owner: "Bence", favorite: true, in: ["spotify--bence"]),
        item("playlist", "liked-anna", "Liked Songs Anna", owner: "Anna", favorite: true, in: ["spotify--anna"]),
        item("playlist", "esti", "Esti chill", owner: "Bence", favorite: true, in: ["tidal--bence"]),
    ]

    static let artists: [JSON] = [
        item("artist", "daft", "Daft Punk", favorite: true, in: ["tidal--bence", "spotify--bence"]),
        item("artist", "taylor", "Taylor Swift", favorite: true, in: ["spotify--anna"]),
    ]

    static let tracks: [JSON] = [
        item("track", "lucky", "Get Lucky", artist: "Daft Punk", album: "Random Access Memories", in: ["tidal--bence", "spotify--bence"]),
        item("track", "dreams", "Dreams", artist: "Fleetwood Mac", album: "Rumours", in: ["spotify--anna"]),
        item("track", "cardigan", "cardigan", artist: "Taylor Swift", album: "folklore", in: ["spotify--anna"]),
        item("track", "sowhat", "So What", artist: "Miles Davis", album: "Kind of Blue", in: ["tidal--bence"]),
    ]

    static var api: MockBackend.MusicAssistantMock {
        var ma = MockBackend.MusicAssistantMock()
        ma.providers = providers
        ma.players = players
        ma.entityPlayerIDs = Dictionary(uniqueKeysWithValues: (speakers.map { ($0.entity, $0.player) }) + [(hifi.entity, hifi.player)])
        ma.library = ["albums": albums, "playlists": playlists, "artists": artists, "tracks": tracks]
        ma.recommendations = [["provider": "tidal--bence", "name": "Custom mixes", "media_type": "folder"],
                              ["provider": "recommendations", "name": "Random albums", "media_type": "folder"]]
        ma.browse = [
            "tidal--bence://recommendations": [["uri": "tidal--bence://folder/mixes", "media_type": "folder", "name": "Custom mixes",
                                               "path": "tidal--bence://recommendations/mixes"]],
            "tidal--bence://recommendations/mixes": [providerItem("playlist", "tidal--bence", "mix1", "My Mix 1"),
                                                    providerItem("playlist", "tidal--bence", "mix2", "My Daily Discovery")],
            "recommendations://random_albums": [albums[4], albums[3], albums[1]],
            "recommendations://most_played_tracks": tracks,
        ]
        ma.search = [
            "artists": [artists[0]],
            "albums": [providerItem("album", "tidal--bence", "disc", "Discovery", artist: "Daft Punk"),
                       providerItem("album", "spotify--anna", "disc", "Discovery", artist: "Daft Punk"), albums[0]],
            "tracks": [providerItem("track", "spotify--anna", "otmt", "One More Time", artist: "Daft Punk"),
                       providerItem("track", "tidal--bence", "otmt", "One More Time", artist: "Daft Punk"), tracks[0]],
            "playlists": [], "radio": [],
        ]
        return ma
    }

    // MARK: Stories

    static let pair = [["media_player.nappali", "media_player.konyha"]]
    static let four = [["media_player.nappali", "media_player.konyha", "media_player.terasz", "media_player.szauna"]]

    static let stories: [Story] = [
        Story(group: "Zene", title: "Főoldal", config: [:],
              variants: [.init(name: "egy hangszóró", states: states()), .init(name: "csoport", states: states(groups: pair))],
              kind: .music(MusicStory(screen: .home(), height: 2300))),
        Story(group: "Zene", title: "Főoldal – csak Anna Spotify", config: [:],
              variants: [.init(name: "alap", states: states())],
              kind: .music(MusicStory(screen: .home(), hidden: ["spotify--bence", "tidal--bence"], height: 1700))),
        Story(group: "Zene", title: "Keresés – fióknevek", config: [:],
              variants: [.init(name: "alap", states: states())],
              kind: .music(MusicStory(screen: .home(query: "Daft Punk")))),
        Story(group: "Zene", title: "Beállítások", config: [:],
              variants: [.init(name: "külön", states: states()), .init(name: "csoport", states: states(groups: pair))],
              kind: .music(MusicStory(screen: .settings, hidden: ["tidal--bence"], height: 844))),
        Story(group: "Zene", title: "Beállítások – források", config: [:],
              variants: [.init(name: "alap", states: states())],
              kind: .music(MusicStory(screen: .sources, hidden: ["tidal--bence"]))),
        Story(group: "Zene", title: "Beállítások – csoportosítás", config: [:],
              variants: [.init(name: "külön", states: states()), .init(name: "két hangszóró", states: states(groups: pair)),
                         .init(name: "négy hangszóró", states: states(groups: four))],
              kind: .music(MusicStory(screen: .grouping))),
        Story(group: "Zene", title: "Most szól", config: [:],
              variants: [.init(name: "egy hangszóró", states: states()), .init(name: "két hangszóró", states: states(groups: pair)),
                         .init(name: "négy hangszóró", states: states(groups: four))],
              kind: .music(MusicStory(screen: .nowPlaying(volumeExpanded: false), height: 760))),
        Story(group: "Zene", title: "Most szól – hangerők lenyitva", config: [:],
              variants: [.init(name: "alap", states: states(groups: four))],
              kind: .music(MusicStory(screen: .nowPlaying(volumeExpanded: true), height: 900))),
    ]
}
#endif
