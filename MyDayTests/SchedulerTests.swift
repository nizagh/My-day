import Foundation
import Testing
@testable import MyDay

struct SchedulerTests {
    typealias C = TestClock

    @Test func placesTaskInFirstFreeSlotAfterNow() {
        let report = C.task("Rapport", 45)
        let bank = C.event("Banque", C.at(10), C.at(11))
        let schedule = Scheduler.plan(C.request(now: C.at(9, 40), tasks: [report], events: [bank]))
        // 9:40 → 10:00 ne suffit pas (20 min) : la tâche passe après la banque.
        #expect(schedule.plannedStarts[report.id] == C.at(11))
    }

    @Test func neverMovesEventsOrFixedTasks() {
        let call = C.task("Appel fixe", 30, planned: C.at(14), fixed: true)
        let bank = C.event("Banque", C.at(10), C.at(11))
        let schedule = Scheduler.plan(C.request(now: C.at(8), tasks: [call], events: [bank]))
        #expect(schedule.blocks.contains { $0.id == bank.id && $0.start == C.at(10) && $0.end == C.at(11) })
        #expect(schedule.blocks.contains { $0.id == call.id && $0.start == C.at(14) && $0.isFixed })
        #expect(schedule.plannedStarts[call.id] == nil)
    }

    @Test func closestDeadlineFirstThenPriority() {
        let later = C.task("Sans échéance urgente", 60, priority: .urgent)
        let soon = C.task("Échéance demain", 60, deadline: C.at(18, dayOffset: 1))
        let schedule = Scheduler.plan(C.request(now: C.at(8), tasks: [later, soon]))
        #expect(schedule.plannedStarts[soon.id] == C.at(8))
        #expect(schedule.plannedStarts[later.id] == C.at(9))
    }

    @Test func respectsTravelTimeBeforeEvent() {
        let dentist = C.event("Dentiste", C.at(14), C.at(14, 30), travel: 20)
        let task = C.task("Courses", 30)
        let schedule = Scheduler.plan(C.request(now: C.at(13, 15), tasks: [task], events: [dentist]))
        // 13:15 → 13:40 ne laisse que 25 min avant le départ : la tâche passe après le rendez-vous.
        #expect(schedule.plannedStarts[task.id] == C.at(14, 30))
    }

    @Test func keepsTaskInsideItsWindow() {
        let milk = C.task("Lait", 15, window: .afterWork)
        let schedule = Scheduler.plan(C.request(now: C.at(9), tasks: [milk]))
        #expect(schedule.plannedStarts[milk.id] == C.at(18))
    }

    @Test func reportsWhenThereIsNoRoom() {
        var prefs = DayPreferences()
        prefs.dayEnd = 10 * 60
        let big = C.task("Trop long", 180)
        let schedule = Scheduler.plan(C.request(now: C.at(8), tasks: [big], prefs: prefs))
        #expect(schedule.unplaced.map(\.taskID) == [big.id])
        #expect(schedule.unplaced.first?.reason == .noRoom)
    }

    @Test func windowAlreadyPassed() {
        let morning = C.task("Sport", 30, window: .morning)
        let schedule = Scheduler.plan(C.request(now: C.at(15), tasks: [morning]))
        #expect(schedule.unplaced.first?.reason == .windowPassed)
    }

    @Test func dependentTaskComesAfterItsDependency() {
        let write = C.task("Écrire", 60, created: 2)
        let send = C.task("Envoyer", 15, priority: .urgent, dependsOn: [write.id], created: 1)
        let schedule = Scheduler.plan(C.request(now: C.at(8), tasks: [send, write]))
        let w = schedule.plannedStarts[write.id], s = schedule.plannedStarts[send.id]
        #expect(w == C.at(8))
        #expect(s == C.at(9))
    }

    @Test func dependencyWithoutRoomMakesTaskWait() {
        var prefs = DayPreferences()
        prefs.dayEnd = 9 * 60
        let write = C.task("Écrire", 120)
        let send = C.task("Envoyer", 15, dependsOn: [write.id])
        let schedule = Scheduler.plan(C.request(now: C.at(8), tasks: [write, send], prefs: prefs))
        #expect(schedule.unplaced.contains { $0.taskID == send.id && $0.reason == .waitingFor("Écrire") })
    }

    @Test func keepsAcceptedPlanWhenStillValid() {
        let task = C.task("Photos", 30, planned: C.at(16))
        let schedule = Scheduler.plan(C.request(now: C.at(9), tasks: [task]))
        #expect(schedule.plannedStarts[task.id] == C.at(16))
    }

    @Test func missedTaskIsPlacedAgain() {
        let task = C.task("Projet", 60, planned: C.at(9))
        let schedule = Scheduler.plan(C.request(now: C.at(10, 2), tasks: [task]))
        #expect(schedule.plannedStarts[task.id] == C.at(10, 5))
    }

    @Test func futureDayStartsAtDayStart() {
        let task = C.task("Demain", 30)
        let schedule = Scheduler.plan(C.request(now: C.at(20), tasks: [task], dayOffset: 1))
        #expect(schedule.plannedStarts[task.id] == C.at(8, dayOffset: 1))
    }

    @Test func doneTasksDoNotTakeTime() {
        let done = C.task("Fait", 60, planned: C.at(10), done: true)
        let next = C.task("Suivante", 60)
        let schedule = Scheduler.plan(C.request(now: C.at(10), tasks: [done, next]))
        #expect(schedule.plannedStarts[next.id] == C.at(10))
        #expect(schedule.blocks.contains { $0.id == done.id && $0.isDone })
    }

    @Test func freeTimeIsWhatRemains() {
        var prefs = DayPreferences()
        prefs.dayEnd = 12 * 60
        let bank = C.event("Banque", C.at(10), C.at(11))
        let schedule = Scheduler.plan(C.request(now: C.at(9), tasks: [], events: [bank], prefs: prefs))
        #expect(schedule.freeMinutes == 120)
    }

    @Test func gapsIgnoreOverlappingBusyRanges() {
        let range = TimeRange(start: C.at(8), end: C.at(12))
        let busy = [TimeRange(start: C.at(9), end: C.at(10)), TimeRange(start: C.at(9, 30), end: C.at(10, 30))]
        let gaps = Scheduler.gaps(in: range, busy: busy)
        #expect(gaps == [TimeRange(start: C.at(8), end: C.at(9)), TimeRange(start: C.at(10, 30), end: C.at(12))])
    }
}
