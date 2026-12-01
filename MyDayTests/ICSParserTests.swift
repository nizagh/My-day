import Foundation
import Testing
@testable import MyDay

/// Calendrier ICS inventé, au format d'Outlook (fuseau Windows, séries, exceptions, annulations).
struct ICSParserTests {
    let sample = """
    BEGIN:VCALENDAR\r
    VERSION:2.0\r
    BEGIN:VTIMEZONE\r
    TZID:Romance Standard Time\r
    END:VTIMEZONE\r
    BEGIN:VEVENT\r
    UID:point-hebdo\r
    SUMMARY:Point hebdo\r
    DTSTART;TZID=Romance Standard Time:20261102T100000\r
    DTEND;TZID=Romance Standard Time:20261102T110000\r
    RRULE:FREQ=WEEKLY;INTERVAL=1;BYDAY=MO;COUNT=10\r
    EXDATE;TZID=Romance Standard Time:20261109T100000\r
    END:VEVENT\r
    BEGIN:VEVENT\r
    UID:point-hebdo\r
    RECURRENCE-ID;TZID=Romance Standard Time:20261116T100000\r
    SUMMARY:Point hebdo (décalé)\r
    DTSTART;TZID=Romance Standard Time:20261117T140000\r
    DTEND;TZID=Romance Standard Time:20261117T150000\r
    END:VEVENT\r
    BEGIN:VEVENT\r
    UID:client-a\r
    SUMMARY:Réunion Client A\\, bilan\r
    DTSTART:20261130T130000Z\r
    DTEND:20261130T143000Z\r
    BEGIN:VALARM\r
    TRIGGER:-PT15M\r
    END:VALARM\r
    END:VEVENT\r
    BEGIN:VEVENT\r
    UID:annule\r
    SUMMARY:Annulé : Atelier\r
    DTSTART:20261130T150000Z\r
    DTEND:20261130T160000Z\r
    END:VEVENT\r
    BEGIN:VEVENT\r
    UID:conge\r
    SUMMARY:Congé\r
    DTSTART;VALUE=DATE:20261201\r
    DTEND;VALUE=DATE:20261202\r
    END:VEVENT\r
    BEGIN:VEVENT\r
    UID:long-titre\r
    SUMMARY:Comité de pilotage avec un titre très\r
      long\r
    DTSTART;TZID=Europe/Paris:20261203T090000\r
    DURATION:PT1H30M\r
    END:VEVENT\r
    END:VCALENDAR\r
    """

    var paris: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris")!
        return c
    }

    func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
        paris.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    @Test func readsEventsAndWindowsTimeZones() {
        let events = ICSParser.parse(sample)
        #expect(events.count == 6)
        let hebdo = events.first { $0.uid == "point-hebdo" && $0.recurrenceID == nil }
        #expect(hebdo?.start == at(2026, 11, 2, 10))
        #expect(hebdo?.rule?.frequency == .weekly)
        #expect(events.first { $0.uid == "client-a" }?.title == "Réunion Client A, bilan")
        #expect(events.first { $0.uid == "long-titre" }?.title == "Comité de pilotage avec un titre très long")
    }

    @Test func expandsSeriesWithExceptionsAndChanges() {
        let occ = ICSParser.occurrences(ICSParser.parse(sample), from: at(2026, 11, 1, 0), to: at(2026, 12, 8, 0))
        let hebdo = occ.filter { $0.title.hasPrefix("Point hebdo") }.map(\.start)
        // 2 nov., (9 nov. supprimé), 16 nov. déplacé au 17 à 14:00, 23 nov., 30 nov., 7 déc.
        #expect(hebdo == [at(2026, 11, 2, 10), at(2026, 11, 17, 14), at(2026, 11, 23, 10),
                          at(2026, 11, 30, 10), at(2026, 12, 7, 10)])
    }

    @Test func skipsCancelledAndAllDayEvents() {
        let titles = ICSParser.occurrences(ICSParser.parse(sample), from: at(2026, 11, 30, 0), to: at(2026, 12, 4, 0))
            .map(\.title)
        #expect(!titles.contains { $0.contains("Atelier") })
        #expect(!titles.contains("Congé"))
        #expect(titles.contains("Réunion Client A, bilan"))
    }

    @Test func durationAndUtcTimes() {
        let occ = ICSParser.occurrences(ICSParser.parse(sample), from: at(2026, 11, 30, 0), to: at(2026, 12, 4, 0))
        let committee = occ.first { $0.title.hasPrefix("Comité") }
        #expect(committee?.start == at(2026, 12, 3, 9))
        #expect(committee?.end == at(2026, 12, 3, 10, 30))
        // 13:00 UTC = 14:00 à Paris en hiver.
        #expect(occ.first { $0.title.hasPrefix("Réunion") }?.start == at(2026, 11, 30, 14))
    }

    @Test func monthlyByOrdinalWeekday() {
        let rule = ICSParser.parseRule("FREQ=MONTHLY;BYDAY=-1FR;COUNT=3")
        let event = ICSEvent(uid: "m", title: "Clôture", start: at(2026, 11, 27, 16), end: at(2026, 11, 27, 17),
                             isAllDay: false, isCancelled: false, isFree: false, recurrenceID: nil, rule: rule,
                             exceptions: [], timeZone: TimeZone(identifier: "Europe/Paris")!)
        #expect(ICSParser.starts(of: event, until: at(2027, 6, 1, 0)) ==
                [at(2026, 11, 27, 16), at(2026, 12, 25, 16), at(2027, 1, 29, 16)])
    }
}
