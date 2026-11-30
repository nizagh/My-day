import SwiftUI

/// Catégorie d'une tâche ou d'un rendez-vous : donne l'icône et la teinte de sa pastille.
enum TaskCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case work, focus, meeting, errand, personal, health, meal, routine

    var id: String { rawValue }

    var label: String {
        switch self {
        case .work: "Travail"
        case .focus: "Concentration"
        case .meeting: "Rendez-vous"
        case .errand: "Courses"
        case .personal: "Perso"
        case .health: "Santé"
        case .meal: "Repas"
        case .routine: "Habitude"
        }
    }

    var symbol: String {
        switch self {
        case .work: "laptopcomputer"
        case .focus: "scope"
        case .meeting: "person.2"
        case .errand: "cart"
        case .personal: "house"
        case .health: "heart"
        case .meal: "fork.knife"
        case .routine: "sun.max"
        }
    }

    var tint: Color {
        switch self {
        case .work: DS.Palette.sage
        case .focus: DS.Palette.slate
        case .meeting: DS.Palette.copper
        case .errand: DS.Palette.slate
        case .personal: DS.Palette.lilac
        case .health: DS.Palette.rose
        case .meal: DS.Palette.amber
        case .routine: DS.Palette.lilac
        }
    }
}

/// Répétition d'une tâche.
enum Recurrence: String, Codable, CaseIterable, Identifiable, Sendable {
    case none, daily, weekdays, weekly

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: "Jamais"
        case .daily: "Tous les jours"
        case .weekdays: "Jours travaillés"
        case .weekly: "Chaque semaine"
        }
    }

    /// Prochaine date après `day` (début de journée), ou `nil` si la tâche ne se répète pas.
    func next(after day: Date, workdays: Set<Int>, calendar: Calendar) -> Date? {
        let start = calendar.startOfDay(for: day)
        switch self {
        case .none:
            return nil
        case .daily:
            return calendar.date(byAdding: .day, value: 1, to: start)
        case .weekly:
            return calendar.date(byAdding: .day, value: 7, to: start)
        case .weekdays:
            var date = start
            for _ in 0..<7 {
                guard let next = calendar.date(byAdding: .day, value: 1, to: date) else { return nil }
                date = next
                if workdays.isEmpty || workdays.contains(calendar.component(.weekday, from: date)) { return date }
            }
            return calendar.date(byAdding: .day, value: 1, to: start)
        }
    }
}
