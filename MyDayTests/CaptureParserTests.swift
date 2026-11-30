import Foundation
import Testing
@testable import MyDay

struct CaptureParserTests {
    typealias C = TestClock

    private func parse(_ text: String) -> ParsedCapture {
        CaptureParser.parse(text, now: C.at(10), calendar: C.calendar)
    }

    @Test func buyMilkTomorrowAfterWork() {
        let p = parse("Acheter du lait demain après le travail")
        #expect(p.title == "Acheter du lait")
        #expect(p.day == C.at(0, dayOffset: 1))
        #expect(p.window == .afterWork)
    }

    @Test func timeDurationAndPriority() {
        let p = parse("Appeler la banque à 14h30 pendant 15 min urgent")
        #expect(p.title == "Appeler la banque")
        #expect(p.time == 14 * 60 + 30)
        #expect(p.duration == 15)
        #expect(p.priority == .urgent)
    }

    @Test func weekdayAndClockTime() {
        let p = parse("Réunion vendredi 9:00")
        #expect(p.title == "Réunion")
        #expect(p.day == C.at(0, dayOffset: 4))
        #expect(p.time == 9 * 60)
    }

    @Test func sameWeekdayMeansNextWeek() {
        #expect(parse("Sport lundi").day == C.at(0, dayOffset: 7))
    }

    @Test func thisEvening() {
        let p = parse("Préparer le rapport ce soir")
        #expect(p.title == "Préparer le rapport")
        #expect(p.day == C.at(0))
        #expect(p.window == .evening)
    }

    @Test func hoursDuration() {
        let p = parse("Rapport en 1h30 important")
        #expect(p.title == "Rapport")
        #expect(p.duration == 90)
        #expect(p.priority == .high)
    }

    @Test func plainSentenceIsKept() {
        let p = parse("arroser les plantes")
        #expect(p.title == "Arroser les plantes")
        #expect(p.day == nil && p.time == nil && p.duration == nil && p.window == nil)
    }
}
