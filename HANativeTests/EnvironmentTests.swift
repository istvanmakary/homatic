import Foundation
import Testing
@testable import HANative

@Suite struct EnvironmentTests {
    @Test func clockIsPinned() { #expect(Date.current == pinnedNow) }
    @Test func runsInHungarian() { #expect(String(localized: "state.on", defaultValue: "On") == "Be") }
}
