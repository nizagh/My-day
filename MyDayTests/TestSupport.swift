import Foundation
@testable import MyDay

/// Horloge de test : lundi 30 novembre 2026, Paris. Données inventées uniquement.
enum TestClock {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris")!
        c.locale = Locale(identifier: "fr_FR")
        c.firstWeekday = 2
        return c
    }()

    /// Lundi 30 novembre 2026 à minuit.
    static let monday: Date = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30))!

    /// Heure `h:m`, `dayOffset` jours après le lundi 30 novembre.
    static func at(_ h: Int, _ m: Int = 0, dayOffset: Int = 0) -> Date {
        let day = calendar.date(byAdding: .day, value: dayOffset, to: monday)!
        return calendar.date(bySettingHour: h, minute: m, second: 0, of: day)!
    }

    static func task(_ title: String, _ duration: Int, planned: Date? = nil, priority: TaskPriority = .normal,
                     deadline: Date? = nil, fixed: Bool = false, window: DayWindow = .anytime,
                     dependsOn: [UUID] = [], done: Bool = false, created: Int = 0) -> EngineTask {
        EngineTask(id: UUID(), title: title, duration: duration, priority: priority, deadline: deadline,
                   isFixed: fixed, plannedStart: planned, window: window, dependsOn: dependsOn, isDone: done,
                   startedAt: nil, createdAt: Date(timeIntervalSince1970: TimeInterval(created)))
    }

    static func event(_ title: String, _ start: Date, _ end: Date, travel: Int = 0) -> EngineEvent {
        EngineEvent(id: UUID(), title: title, start: start, end: end, travelBefore: travel)
    }

    static func request(now: Date, tasks: [EngineTask], events: [EngineEvent] = [], dayOffset: Int = 0,
                        prefs: DayPreferences = DayPreferences()) -> ScheduleRequest {
        ScheduleRequest(day: at(12, dayOffset: dayOffset), now: now, tasks: tasks, events: events,
                        preferences: prefs, calendar: calendar)
    }
}
