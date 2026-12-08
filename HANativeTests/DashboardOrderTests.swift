import Foundation
import Testing
@testable import HANative

@MainActor
@Suite struct DashboardOrderTests {
    func d(_ path: String?, sidebar: Bool = true) -> DashboardInfo {
        DashboardInfo(urlPath: path, title: path ?? "Áttekintés", icon: nil, showInSidebar: sidebar)
    }

    @Test func ids() {
        #expect(DashboardOrder.ids("") == [])
        #expect(DashboardOrder.ids("a\nb") == ["a", "b"])
    }

    @Test func emptyKeepsHAOrder() {
        let list = [d(nil), d("a"), d("b")]
        #expect(DashboardOrder.apply(list, raw: "") == list)
    }

    @Test func savedFirstThenNewInHAOrder() {
        let list = [d(nil), d("a"), d("b"), d("c")]
        let out = DashboardOrder.apply(list, raw: "c\n_default\ngone")
        #expect(out.map(\.id) == ["c", "_default", "a", "b"])
    }

    @Test func musicHasItsOwnID() {
        let music = DashboardInfo(urlPath: "music-assistant", title: "Zene", icon: nil, kind: .music)
        #expect(music.id == "_music")
        #expect(DashboardOrder.apply([d("a"), music], raw: "_music").map(\.id) == ["_music", "a"])
    }

    @Test func tabsAreTheFirstFourSidebarDashboards() {
        let list = [d(nil), d("hidden", sidebar: false), d("a"), d("b"), d("c"), d("e")]
        #expect(DashboardOrder.tabs(list).map(\.id) == ["_default", "a", "b", "c"])
        #expect(RootView.maxDashboardTabs == 4)
    }
}
