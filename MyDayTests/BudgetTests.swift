import Foundation
import Testing
@testable import MyDay

struct BudgetTests {
    typealias C = TestClock

    @Test func balanceAddsUpAndGroupsByClient() {
        var prefs = DayPreferences()
        prefs.dayStart = 8 * 60
        prefs.dayEnd = 18 * 60
        let client = UUID()
        let meeting = C.event("Réunion client", C.at(14), C.at(15, 15))
        let report = C.task("Rapport", 45)
        let request = C.request(now: C.at(11), tasks: [report], events: [meeting], prefs: prefs)
        let schedule = Scheduler.plan(request)
        let budget = BudgetCalculator.budget(schedule: schedule, request: request) { block in
            block.id == meeting.id ? client : nil
        }
        #expect(budget.total == 600)
        #expect(budget.spent == 180)
        #expect(budget.free == 600 - 180 - 75 - 45)
        #expect(budget.spent + budget.reserved + budget.free == budget.total)
        #expect(budget.reservedByGroup[client] == 75)
        #expect(budget.reservedByGroup[nil] == 45)
        #expect(budget.balance == budget.free)
    }

    @Test func overdrawnWhenTasksDoNotFit() {
        var prefs = DayPreferences()
        prefs.dayEnd = 10 * 60
        let request = C.request(now: C.at(9), tasks: [C.task("Long", 90)], prefs: prefs)
        let budget = BudgetCalculator.budget(schedule: Scheduler.plan(request), request: request) { _ in nil }
        #expect(budget.free == 60)
        #expect(budget.balance == -30)
    }

    @Test func todaysPrioritiesComeFirst() {
        var focus = C.task("Priorité 1", 30, created: 5)
        focus.focusRank = 1
        let urgent = C.task("Échéance", 30, deadline: C.at(18), created: 1)
        let schedule = Scheduler.plan(C.request(now: C.at(8), tasks: [urgent, focus]))
        #expect(schedule.plannedStarts[focus.id] == C.at(8))
        #expect(schedule.plannedStarts[urgent.id] == C.at(8, 30))
    }

    @Test func attentionScore() {
        let calm = ClientAttentionInput(daysSinceContact: 1, followUpDays: 10, overdueTasks: 0, dueTodayTasks: 0,
                                        eventsToday: 0, openTasks: 0)
        let late = ClientAttentionInput(daysSinceContact: 11, followUpDays: 10, overdueTasks: 0, dueTodayTasks: 0,
                                        eventsToday: 0, openTasks: 1)
        let overdue = ClientAttentionInput(daysSinceContact: nil, followUpDays: 10, overdueTasks: 1, dueTodayTasks: 0,
                                           eventsToday: 0, openTasks: 1)
        #expect(ClientAttention.score(calm) < 0.5)
        #expect(ClientAttention.needsFollowUp(late))
        #expect(ClientAttention.score(late) >= 0.85)
        #expect(ClientAttention.score(overdue) == 1)
    }

    @Test func weekTotalsAndOverrun() {
        let a = UUID()
        let totals = TimeReport.totals([
            TimeEntry(group: a, planned: 60, actual: 90),
            TimeEntry(group: a, planned: 30, actual: 20),
            TimeEntry(group: a, planned: 45, actual: nil),
            TimeEntry(group: nil, planned: 30, actual: 30),
        ])
        #expect(totals[a] == GroupTotals(planned: 135, actual: 110, overrun: 30))
        #expect(totals[nil] == GroupTotals(planned: 30, actual: 30, overrun: 0))
    }
}
