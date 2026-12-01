import Foundation
import SwiftData
import Testing
@testable import MyDay

/// Tests ajoutés lors de l'audit App Store (sécurité, RGPD, widgets). Données inventées uniquement.
struct SecurityAndDataTests {
    typealias C = TestClock

    // MARK: - Lien du calendrier : HTTPS uniquement

    @Test func calendarLinkAcceptsOnlyHTTPS() {
        #expect(CalendarFeed.normalizedURL("https://outlook.example.com/cal.ics")?.absoluteString
                == "https://outlook.example.com/cal.ics")
        #expect(CalendarFeed.normalizedURL("  webcal://outlook.example.com/cal.ics ")?.scheme == "https")
        #expect(CalendarFeed.normalizedURL("http://outlook.example.com/cal.ics") == nil)
        #expect(CalendarFeed.normalizedURL("ftp://example.com/cal.ics") == nil)
        #expect(CalendarFeed.normalizedURL("pas un lien") == nil)
        #expect(CalendarFeed.normalizedURL("") == nil)
    }

    // MARK: - Widgets : le solde avance avec l'heure

    private func snapshot() -> WidgetSnapshot {
        WidgetSnapshot(
            dayStart: C.at(8), dayEnd: C.at(18),
            blocks: [
                .init(title: "Réunion", start: C.at(10), end: C.at(11), isEvent: true, isDone: false,
                      travelMinutes: 15, clientName: "Client A", colorIndex: 0),
                .init(title: "Rapport", start: C.at(14), end: C.at(14, 30), isEvent: false, isDone: false,
                      travelMinutes: 0, clientName: nil, colorIndex: nil),
            ],
            freeSlots: [.init(start: C.at(9), end: C.at(9, 45)), .init(start: C.at(11), end: C.at(14)),
                        .init(start: C.at(14, 30), end: C.at(18))],
            unplacedMinutes: 30, focus: [], followUps: 1)
    }

    @Test func widgetBalanceFollowsTime() {
        let snap = snapshot()
        #expect(snap.freeMinutes(at: C.at(9)) == 45 + 180 + 210)
        #expect(snap.balance(at: C.at(9)) == 435 - 30)
        #expect(snap.freeMinutes(at: C.at(12)) == 120 + 210)
        #expect(snap.spentMinutes(at: C.at(12)) == 240)
        #expect(snap.next(at: C.at(10, 30))?.title == "Réunion")
        #expect(snap.next(at: C.at(11))?.title == "Rapport")
        #expect(snap.clientShares(at: C.at(10, 30)).first?.minutes == 30)
    }

    @Test func oldWidgetSnapshotStillReadable() throws {
        // Résumé écrit par une version précédente (sans « hideDetails ») : il doit rester lisible.
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot())) as! [String: Any]
        json.removeValue(forKey: "hideDetails")
        let data = try JSONSerialization.data(withJSONObject: json)
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: data)
        #expect(decoded.hideDetails == nil)
        #expect(decoded.blocks.count == 2)
    }

    // MARK: - Export RGPD

    @Test func exportRoundTrip() throws {
        let export = DataExport(
            exportedAt: C.at(12), app: "MyDay", firstName: "Camille", preferences: DayPreferences(),
            tasks: [.init(id: UUID(), title: "Tâche", notes: "", durationMinutes: 30, priority: "Normale",
                          day: C.at(0), plannedStart: nil, deadline: nil, isFixed: false, isDone: false,
                          doneAt: nil, actualMinutes: nil, category: "Perso", recurrence: "Jamais", clientID: nil,
                          focusRank: 1, isDropped: false, createdAt: C.at(8))],
            events: [], clients: [.init(id: UUID(), name: "Client A", notes: "", followUpDays: 10,
                                        lastContact: nil, isFavorite: false, createdAt: C.at(8))])
        let data = try export.encoded()
        #expect(try DataExport.decode(data) == export)
        #expect(String(decoding: data, as: UTF8.self).contains("\"firstName\" : \"Camille\""))
    }

    @Test func weekdaysRecurrenceSkipsWeekend() {
        var cal = C.calendar
        cal.firstWeekday = 2
        let friday = C.at(0, dayOffset: 4)
        let next = Recurrence.weekdays.next(after: friday, workdays: [2, 3, 4, 5, 6], calendar: cal)
        #expect(next == C.at(0, dayOffset: 7))
    }

    // MARK: - Magasin de données (base en mémoire)

    @MainActor
    private func makeStore() throws -> PlannerStore {
        let container = try ModelContainer(for: PlanTask.self, PlanEvent.self, PlanClient.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let defaults = UserDefaults(suiteName: "myday.tests.\(UUID().uuidString)")!
        return PlannerStore(context: ModelContext(container), defaults: defaults)
    }

    @MainActor
    @Test func atMostThreePrioritiesPerDay() throws {
        let store = try makeStore()
        let tasks = (1...4).map { PlanTask(title: "Tâche \($0)", durationMinutes: 15, day: store.today) }
        for task in tasks { store.add(task) }
        #expect(store.addToFocus(tasks[0]))
        #expect(store.addToFocus(tasks[1]))
        #expect(store.addToFocus(tasks[2]))
        #expect(!store.addToFocus(tasks[3]))
        store.removeFromFocus(tasks[0])
        #expect(store.focusTasks(on: store.today).map(\.focusRank) == [1, 2])
    }

    @MainActor
    @Test func exportThenEraseEverything() throws {
        let store = try makeStore()
        let client = PlanClient(name: "Client A")
        store.addClient(client)
        let task = PlanTask(title: "Appeler Client A", durationMinutes: 10, day: store.today)
        task.clientID = client.id
        store.add(task)
        store.firstName = "Camille"

        let export = store.makeExport()
        #expect(export.tasks.count == 1)
        #expect(export.clients.map(\.name) == ["Client A"])
        #expect(export.tasks.first?.clientID == client.id)

        store.eraseAllData()
        #expect(store.tasks.isEmpty)
        #expect(store.clients.isEmpty)
        #expect(store.events.isEmpty)
        #expect(store.firstName.isEmpty)
        #expect(store.makeExport().tasks.isEmpty)
    }

    @MainActor
    @Test func recurringTaskNotDuplicatedWhenRechecked() throws {
        let store = try makeStore()
        let task = PlanTask(title: "Point quotidien", durationMinutes: 15, day: store.today)
        task.recurrence = .daily
        store.add(task)
        store.toggleDone(task)
        store.toggleDone(task)
        store.toggleDone(task)
        let tomorrow = store.calendar.date(byAdding: .day, value: 1, to: store.today)!
        #expect(store.tasks(on: tomorrow).filter { $0.title == "Point quotidien" }.count == 1)
    }
}
