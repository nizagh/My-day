import Foundation
import Testing
@testable import MyDay

struct AdjusterTests {
    typealias C = TestClock

    /// L'exemple du cahier des charges : le rendez-vous dure 30 min de plus.
    @Test func appointmentRunsLate() {
        let project = C.task("Projet", 60, planned: C.at(9), done: true)
        let shopping = C.task("Courses", 30, planned: C.at(11))
        let lunch = C.task("Déjeuner", 60, planned: C.at(12))
        let appointment = C.event("Rendez-vous", C.at(10), C.at(11, 30))
        let request = C.request(now: C.at(11, 30), tasks: [project, shopping, lunch], events: [appointment])
        let proposal = Adjuster.propose(request, nextDay: C.at(0, dayOffset: 1))

        #expect(proposal.significantChanges.count == 1)
        let change = proposal.significantChanges.first
        #expect(change?.taskID == shopping.id)
        #expect(change?.kind == .moved(from: C.at(11), to: C.at(11, 30)))
        #expect(change?.reason.isEmpty == false)
        // Le déjeuner garde sa place, le rendez-vous n'est jamais touché.
        #expect(proposal.schedule.plannedStarts[lunch.id] == C.at(12))
        #expect(proposal.schedule.blocks.contains { $0.id == appointment.id && $0.end == C.at(11, 30) })
    }

    @Test func overlapIsExplained() {
        let task = C.task("Courses", 30, planned: C.at(10, 15))
        let meeting = C.event("Banque", C.at(10), C.at(11))
        let request = C.request(now: C.at(9), tasks: [task], events: [meeting])
        let proposal = Adjuster.propose(request, nextDay: C.at(0, dayOffset: 1))
        #expect(proposal.significantChanges.first?.reason.contains("Banque") == true)
    }

    @Test func newTaskIsPlacedSilently() {
        let task = C.task("Nouvelle", 30)
        let proposal = Adjuster.propose(C.request(now: C.at(9), tasks: [task]), nextDay: C.at(0, dayOffset: 1))
        #expect(proposal.significantChanges.isEmpty)
        #expect(proposal.silentChanges.first?.kind == .placed(at: C.at(9)))
    }

    @Test func lowestPriorityWithoutDeadlineIsPostponed() {
        var prefs = DayPreferences()
        prefs.dayEnd = 12 * 60
        let important = C.task("Important", 60, planned: C.at(9), deadline: C.at(18))
        let photos = C.task("Photos", 60, planned: C.at(10))
        let meeting = C.event("Réunion", C.at(9, 30), C.at(10, 30))
        let request = C.request(now: C.at(8, 55), tasks: [important, photos], events: [meeting], prefs: prefs)
        let tomorrow = C.at(0, dayOffset: 1)
        let proposal = Adjuster.propose(request, nextDay: tomorrow)

        #expect(proposal.changes.contains { $0.taskID == photos.id && $0.kind == .postponed(from: C.at(10), toDay: tomorrow) })
        #expect(proposal.schedule.plannedStarts[important.id] != nil)
    }

    @Test func reorderPutsClosestDeadlineFirst() {
        let photos = C.task("Photos", 60, planned: C.at(9))
        let report = C.task("Rapport", 60, planned: C.at(10), deadline: C.at(18))
        let proposal = Adjuster.propose(C.request(now: C.at(9), tasks: [photos, report]), reorder: true,
                                        nextDay: C.at(0, dayOffset: 1))
        #expect(proposal.schedule.plannedStarts[report.id] == C.at(9))
        #expect(proposal.schedule.plannedStarts[photos.id] == C.at(10))
        #expect(proposal.significantChanges.count == 2)
    }
}
