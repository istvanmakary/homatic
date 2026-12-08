import Foundation
import Testing
@testable import HANative

@Suite struct EnergyRangeTests {
    @Test func dayIsTodayByDefault() {
        let r = EnergyRange()
        #expect(r.unit == .day && r.isCurrent)
        #expect(r.bucket == "hour" && r.bucketUnit == .hour)
        #expect(r.title == String(localized: "Today"))
        #expect(r.interval.start == Calendar.current.startOfDay(for: pinnedNow))
        #expect(r.interval.duration == 86400)
    }

    @Test func stepping() {
        var r = EnergyRange()
        r.step(-1)
        #expect(!r.isCurrent)
        #expect(r.interval.end == Calendar.current.startOfDay(for: pinnedNow))
        #expect(r.title != String(localized: "Today"))
        r.step(1)
        #expect(r.isCurrent)
    }

    @Test func buckets() {
        #expect(EnergyRange(unit: .week).bucket == "day")
        #expect(EnergyRange(unit: .month).bucket == "day")
        #expect(EnergyRange(unit: .year).bucket == "month")
        #expect(EnergyRange(unit: .year).bucketUnit == .month)
        #expect(EnergyRange(unit: .month).interval.start == date("2026-11-30T23:00:00Z")) // Dec 1, Budapest
    }

    @Test func keyChangesWithThePeriod() {
        var r = EnergyRange()
        let k = r.key
        r.step(-1)
        #expect(r.key != k)
        #expect(EnergyRange(unit: .week).key != k)
        #expect(EnergyRange.label(.week) == String(localized: "Week"))
    }
}

@MainActor
@Suite struct EnergyModelTests {
    @Test func totalsAndConsumption() {
        let m = EnergyModel()
        let d1 = pinnedNow, d2 = pinnedNow.addingTimeInterval(3600)
        m.gridFrom = ["g"]; m.gridTo = ["r"]; m.solar = ["s"]; m.batteryOut = ["bo"]; m.batteryIn = ["bi"]
        m.changes = ["g": [d1: 1, d2: 2], "r": [d1: 0.5], "s": [d2: 4], "bo": [d1: 1], "bi": [d2: 1.5]]
        #expect(m.at(["g", "s"], d2) == 6)
        #expect(m.at(["missing"], d1) == 0)
        #expect(m.fromGrid == 3 && m.toGrid == 0.5 && m.solarTotal == 4)
        #expect(m.consumption == 3 + 4 + 1 - 0.5 - 1.5)
        m.changes = ["r": [d1: 10]]
        #expect(m.consumption == 0) // never negative
    }

    @Test func loadFromTheEnergySettings() async {
        let mock = MockBackend()
        let store = await connectedStore(mock)
        let m = EnergyModel()
        await m.load(store, range: EnergyRange())
        #expect(m.loaded && !m.noPrefs)
        #expect(!m.gridFrom.isEmpty && !m.gridTo.isEmpty && !m.solar.isEmpty && !m.gas.isEmpty && !m.water.isEmpty)
        #expect(!m.devices.isEmpty)
        // today, hourly, up to the pinned now (10:41 in Budapest): 00…10
        #expect(m.buckets.count == 11)
        #expect(m.buckets.first == Calendar.current.startOfDay(for: pinnedNow))
        #expect(m.allSeries.count == m.gridFrom.count + m.gridTo.count + m.solar.count)
        #expect(m.consumption >= 0)
    }

    @Test func unitFromTheEntity() async {
        let store = await connectedStore(MockBackend(states: ["sensor.gas": state("1", ["unit_of_measurement": "m³"])]))
        let m = EnergyModel()
        #expect(m.unit(["sensor.gas"], store: store, default: "kWh") == "m³")
        #expect(m.unit(["sensor.none"], store: store, default: "kWh") == "kWh")
        #expect(m.unit([], store: store, default: "kWh") == "kWh")
    }
}
