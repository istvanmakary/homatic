import Foundation
import Testing
@testable import HANative

@Suite struct DeepLinkTests {
    @Test func roundTrip() {
        let url = DeepLink.entity("light.nappali_lampa")!
        #expect(url.absoluteString == "homatic://entity/light.nappali_lampa")
        #expect(DeepLink.entityID(url) == "light.nappali_lampa")
    }

    @Test(arguments: ["https://entity/light.x", "homatic://other/light.x", "homatic://entity/nodot",
                      "homatic://entity/a.b.c", "homatic://entity/light.x%3Bdrop"])
    func rejects(_ s: String) {
        #expect(DeepLink.entityID(URL(string: s)!) == nil)
    }
}
