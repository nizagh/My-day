import Foundation
import Testing
@testable import MyDay

struct RecommenderTests {
    typealias C = TestClock

    @Test func plannedTaskThatStartsNow() {
        let report = C.task("Rapport", 45, deadline: C.at(18, dayOffset: 1))
        let dentist = C.event("Dentiste", C.at(14), C.at(14, 30))
        let request = C.request(now: C.at(11), tasks: [report], events: [dentist])
        let rec = RuleRecommender().recommend(schedule: Scheduler.plan(request), request: request)
        #expect(rec?.headline == "Rapport")
        #expect(rec?.action == .start(report.id))
        #expect(rec?.reason.contains("Dentiste") == true)
    }

    @Test func suggestsMostUrgentTaskThatFitsFreeTime() {
        let photos = C.task("Photos", 30, planned: C.at(16))
        let report = C.task("Rapport", 45, planned: C.at(15), deadline: C.at(18, dayOffset: 1))
        let dentist = C.event("Dentiste", C.at(14), C.at(14, 30))
        let request = C.request(now: C.at(11), tasks: [photos, report], events: [dentist])
        let rec = RuleRecommender().recommend(schedule: Scheduler.plan(request), request: request)
        #expect(rec?.headline == "Rapport")
        #expect(rec?.action == .start(report.id))
        #expect(rec?.reason.contains("3 h de libre avant « Dentiste »") == true)
        #expect(rec?.reason.contains("demain") == true)
    }

    @Test func runningTaskIsToFinish() {
        var task = C.task("Projet", 60, planned: C.at(9))
        task.startedAt = C.at(9)
        let request = C.request(now: C.at(9, 20), tasks: [task])
        let rec = RuleRecommender().recommend(schedule: Scheduler.plan(request), request: request)
        #expect(rec?.action == .finish(task.id))
    }

    @Test func duringAnEventAnnouncesWhatComesNext() {
        let task = C.task("Courses", 30, planned: C.at(11))
        let bank = C.event("Banque", C.at(10), C.at(11))
        let request = C.request(now: C.at(10, 30), tasks: [task], events: [bank])
        let rec = RuleRecommender().recommend(schedule: Scheduler.plan(request), request: request)
        #expect(rec?.headline == "Courses")
        #expect(rec?.action == Recommendation.Action.none)
    }

    @Test func nothingToDo() {
        let request = C.request(now: C.at(10), tasks: [])
        #expect(RuleRecommender().recommend(schedule: Scheduler.plan(request), request: request) == nil)
    }
}
