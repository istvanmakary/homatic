import Foundation
import Testing
@testable import HANative

@Suite struct CredentialsTests {
    @Test(arguments: [
        ("homeassistant.local:8123", "http", "http://homeassistant.local:8123"),
        ("  192.168.1.10:8123/  ", "http", "http://192.168.1.10:8123"),
        ("abc.ui.nabu.casa", "https", "https://abc.ui.nabu.casa"),
        ("HTTPS://abc.ui.nabu.casa/lovelace/0?x=1#f", "http", "https://abc.ui.nabu.casa"),
    ])
    func normalize(raw: String, scheme: String, expected: String) {
        #expect(Credentials.normalize(raw, defaultScheme: scheme)?.absoluteString == expected)
    }

    @Test(arguments: ["", "   ", "ftp://host", "http://", "://x"])
    func normalizeRejects(_ raw: String) {
        #expect(Credentials.normalize(raw, defaultScheme: "http") == nil)
    }

    @Test func websocketURL() {
        #expect(Credentials.websocketURL(URL(string: "http://ha.local:8123")!).absoluteString == "ws://ha.local:8123/api/websocket")
        #expect(Credentials.websocketURL(URL(string: "https://x.ui.nabu.casa/foo?q=1")!).absoluteString
                == "wss://x.ui.nabu.casa/api/websocket")
    }

    @Test func authCodableAndIdentity() throws {
        for a: Credentials.Auth in [.longLived("abcdefghij"), .oauth(refresh: "r-123456789")] {
            let back = try JSONDecoder().decode(Credentials.Auth.self, from: JSONEncoder().encode(a))
            #expect(back == a)
        }
        #expect(Credentials.Auth.longLived("abcdefghij").id == "llat-efghij")
        #expect(Credentials.Auth.oauth(refresh: "r-123456789").id == "oauth-456789")
        #expect(Credentials.Auth.longLived("x").id != Credentials.Auth.oauth(refresh: "x").id)
    }
}

@Suite struct ServerAddressTests {
    let auth = Credentials.Auth.longLived("t")

    @Test func bothAddresses() throws {
        let c = try ServerAddress.validate(local: "ha.local:8123", remote: "x.ui.nabu.casa", auth: auth, ssids: ["Home"])
        #expect(c.localURL?.absoluteString == "http://ha.local:8123")
        #expect(c.remoteURL?.absoluteString == "https://x.ui.nabu.casa")
        #expect(c.homeSSIDs == ["Home"])
    }

    @Test func eitherAloneIsEnough() throws {
        #expect(try ServerAddress.validate(local: "ha.local", remote: "", auth: auth).remoteURL == nil)
        #expect(try ServerAddress.validate(local: "", remote: "x.ui.nabu.casa", auth: auth).localURL == nil)
    }

    @Test func errors() {
        #expect(throws: ServerAddress.Invalid.self) { try ServerAddress.validate(local: "", remote: "", auth: auth) }
        #expect(throws: ServerAddress.Invalid.self) { try ServerAddress.validate(local: "ftp://x", remote: "", auth: auth) }
        #expect(throws: ServerAddress.Invalid.self) { try ServerAddress.validate(local: "", remote: "http://x.ui.nabu.casa", auth: auth) }
        #expect(throws: ServerAddress.Invalid.self) { try ServerAddress.validate(local: "ha.local", remote: "ftp://y", auth: auth) }
    }
}

/// Runs on the dedicated test simulator; puts back whatever was saved there.
@Suite(.serialized) struct CredentialsStorageTests {
    @Test func saveLoadClear() {
        let previous = Credentials.load()
        defer { if let previous { previous.save() } else { Credentials.clear() } }

        let c = Credentials(localURL: URL(string: "http://ha.local:8123"), remoteURL: URL(string: "https://x.ui.nabu.casa"),
                            homeSSIDs: ["Otthon"], auth: .oauth(refresh: "refresh-token"))
        c.save()
        #expect(Credentials.load() == c)
        Credentials.clear()
        #expect(Credentials.load() == nil)
    }
}
