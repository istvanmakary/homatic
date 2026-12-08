import Foundation
import Testing
@testable import HANative

@MainActor
@Suite(.serialized) struct RouteTests {
    let local = URL(string: "http://127.0.0.1:9")!  // nothing listens: refused at once
    let remote = URL(string: "https://x.ui.nabu.casa")!

    @Test func singleAddress() async {
        let onlyRemote = Credentials(localURL: nil, remoteURL: remote, auth: .longLived("t"))
        #expect(await HARoute.pick(onlyRemote, path: nil)! == (remote, .remote))
        let onlyLocal = Credentials(localURL: local, remoteURL: nil, auth: .longLived("t"))
        #expect(await HARoute.pick(onlyLocal, path: nil)! == (local, .local))
        #expect(await HARoute.pick(Credentials(auth: .longLived("t")), path: nil) == nil)
    }

    @Test func recentLocalFailureGoesRemote() async {
        let c = Credentials(localURL: local, remoteURL: remote, auth: .longLived("t"))
        #expect(await HARoute.pick(c, path: nil, localFailedAt: Date().addingTimeInterval(-10))! == (remote, .remote))
    }

    @Test func homeWifiByName() async {
        let saved = HARoute.currentSSID
        defer { HARoute.currentSSID = saved }
        let c = Credentials(localURL: local, remoteURL: remote, homeSSIDs: ["Otthon"], auth: .longLived("t"))
        HARoute.currentSSID = { "Otthon" }
        #expect(await HARoute.pick(c, path: nil)! == (local, .local))
        HARoute.currentSSID = { "Kávézó" }
        #expect(await HARoute.pick(c, path: nil)! == (remote, .remote))
    }

    @Test func localNotAnsweringAsHAGoesRemote() async {
        let saved = HARoute.currentSSID
        defer { HARoute.currentSSID = saved }
        HARoute.currentSSID = nil
        let c = Credentials(localURL: local, remoteURL: remote, auth: .longLived("t"))
        #expect(await HARoute.looksLikeHA(local, timeout: 1) == false)
        #expect(await HARoute.pick(c, path: nil)! == (remote, .remote))
    }

    @Test func errorTexts() {
        #expect(HAError.notConnected.errorDescription == "Nincs kapcsolat")
        #expect(HAError.server("boom").errorDescription == "boom")
        #expect(HARoute.local.title != HARoute.remote.title)
    }
}
