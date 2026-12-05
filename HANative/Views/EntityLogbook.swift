import SwiftUI

/// The last `hours` of logbook entries for one entity. Owned by the more-info sheet, so scrolling rows in and out
/// of view does not reload it or reset the paging.
@Observable
@MainActor
final class LogbookModel {
    private(set) var entries: [LogbookEntry] = []
    private(set) var loaded = false
    private(set) var failed = false
    var limit = LogbookModel.pageSize

    static let pageSize = 50

    func load(_ store: HAStore, entityID: String, hours: Double) async {
        do {
            entries = try await store.logbook(entityID: entityID, hours: hours)
            failed = false
        } catch is CancellationError {
            return
        } catch {
            failed = !loaded
        }
        loaded = true
    }
}

/// "Napló (48 óra)": newest first, one section per day; each row says what happened and who / what did it.
struct EntityLogbookSections: View {
    let entity: EntityModel
    let model: LogbookModel
    @Environment(HAStore.self) private var store

    var body: some View {
        if !model.loaded {
            Section(Self.title) { ProgressView().frame(maxWidth: .infinity) }
        } else if model.entries.isEmpty {
            Section(Self.title) {
                Text(model.failed ? String(localized: "Couldn't load the logbook") : String(localized: "No events in the last 48 hours"))
                    .foregroundStyle(.secondary)
            }
        } else {
            let shown = Array(model.entries.prefix(model.limit))
            let days = Dictionary(grouping: shown) { Calendar.current.startOfDay(for: $0.when) }
            let order = days.keys.sorted(by: >)
            ForEach(order, id: \.self) { day in
                Section {
                    ForEach(days[day] ?? []) { LogbookRow(entity: entity, entry: $0) }
                    if day == order.last, model.entries.count > model.limit {
                        Button("Show more") { model.limit += LogbookModel.pageSize }
                    }
                } header: {
                    if day == order.first {
                        Text(verbatim: "\(Self.title) · \(dayTitle(day))")
                    } else {
                        Text(dayTitle(day))
                    }
                }
            }
        }
    }

    static var title: String { String(localized: "Logbook (48 hours)") }

    private func dayTitle(_ d: Date) -> String {
        let cal = Calendar.current
        let now = Date.current
        if cal.isDate(d, inSameDayAs: now) { return String(localized: "Today") }
        if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(d, inSameDayAs: y) { return String(localized: "Yesterday") }
        return d.formatted(.dateTime.month(.wide).day().weekday(.wide))
    }
}

private struct LogbookRow: View {
    let entity: EntityModel
    let entry: LogbookEntry
    @Environment(HAStore.self) private var store

    var body: some View {
        let past = pastEntity
        let cause = self.cause
        HStack(spacing: 12) {
            Image(systemName: Icons.symbol(mdi: nil, entity: past))
                .font(.body)
                .foregroundStyle(Format.stateColor(past) ?? .secondary)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(what)
                Label(cause.text, systemImage: cause.symbol)
                    .labelStyle(.titleAndIcon)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Text(entry.when.formatted(.dateTime.hour().minute()))
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    /// The entity as it was then: past state, no live attributes.
    private var pastEntity: EntityModel { entity.snapshot(state: entry.state ?? entity.state) }

    private var what: String {
        if let s = entry.state { return Format.stateText(entity, state: s) }
        return Format.humanize(entry.message ?? String(localized: "Event"))
    }

    /// Who or what did it: a person, then an automation / script / scheduler, then a device or other entity.
    private var cause: (text: String, symbol: String) {
        if let uid = entry.contextUserID {
            return (store.personName(userID: uid) ?? String(localized: "User"), "person.fill")
        }
        let name = entry.contextName ?? entry.contextEntityID.map { store.entity($0).name }
        switch entry.contextDomain ?? entry.contextEntityID?.split(separator: ".").first.map(String.init) {
        case "automation":
            return (name ?? String(localized: "Automation"), "gearshape.2")
        case "script":
            return (name ?? String(localized: "Script"), "scroll")
        case "scheduler":
            return ((name ?? String(localized: "Scheduler")).replacingOccurrences(of: "Scheduler -> ", with: ""), "calendar.badge.clock")
        default:
            break
        }
        if entry.contextEventType == "call_service" {
            return ("Home Assistant", "house")
        }
        if entry.contextState != nil, let id = entry.contextEntityID {
            // Caused by another entity's state change (group member, linked light…).
            return (store.entity(id).name, "link")
        }
        if let name { return (name, "button.programmable") }
        return (String(localized: "Manual / device"), "hand.tap")
    }
}
