import Foundation
import Testing
@testable import HANative

@Suite struct JSONTests {
    @Test func decodesEveryKind() throws {
        let j = try JSON.from(data: Data(#"{"a":null,"b":true,"c":1.5,"d":"x","e":[1,"2"],"f":{"g":3}}"#.utf8))
        #expect(j["a"] == .null)
        #expect(j["b"] == .bool(true))
        #expect(j["c"] == .number(1.5))
        #expect(j["d"] == .string("x"))
        #expect(j["e"] == [1, "2"])
        #expect(j["f"]?["g"] == 3)
    }

    @Test func roundTripsAndWritesIntegersWithoutFraction() throws {
        let j: JSON = ["n": 3, "f": 2.5, "s": "x", "l": [true, nil]]
        #expect(try JSON.from(data: j.data()) == j)
        #expect(String(decoding: try JSON.number(42).data(), as: UTF8.self) == "42")
        #expect(String(decoding: try JSON.number(2.5).data(), as: UTF8.self) == "2.5")
    }

    @Test func subscriptsAreSafe() {
        let j: JSON = ["list": [1, 2]]
        #expect(j["missing"] == nil)
        #expect(j["list"]?[1] == 2)
        #expect(j["list"]?[5] == nil)
        #expect(JSON.string("x")["k"] == nil)
        #expect(JSON.string("x")[0] == nil)
    }

    @Test func scalarAccessors() {
        #expect(JSON.number(3).string == "3")
        #expect(JSON.number(3.25).string == "3.25")
        #expect(JSON.bool(false).string == "false")
        #expect(JSON.null.string == nil)
        #expect(JSON.string("21.5").double == 21.5)
        #expect(JSON.string("abc").double == nil)
        #expect(JSON.number(7.9).int == 7)
        #expect(JSON.string("true").bool == true)
        #expect(JSON.string("false").bool == false)
        #expect(JSON.string("yes").bool == nil)
        #expect(JSON.null.isNull)
        #expect(JSON.object([:]).object == [:])
        #expect(JSON.number(1).array == nil)
    }

    @Test func displayString() {
        #expect(JSON.null.displayString == "–")
        #expect(JSON.array(["a", 1]).displayString == "a, 1")
        #expect(JSON.object(["k": 1]).displayString == "{…}")
        #expect(JSON.bool(true).displayString == "true")
    }
}
