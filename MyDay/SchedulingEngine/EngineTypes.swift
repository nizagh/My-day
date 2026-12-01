import Foundation

// Types du moteur de planification.
// Le moteur n'importe ni SwiftUI ni SwiftData : il ne travaille que sur ces valeurs simples,
// ce qui le rend testable et remplaçable (un service d'IA facultatif pourra s'y brancher plus tard).

/// Priorité d'une tâche.
enum TaskPriority: Int, Codable, CaseIterable, Sendable, Comparable {
    case low = 0, normal = 1, high = 2, urgent = 3

    static func < (lhs: TaskPriority, rhs: TaskPriority) -> Bool { lhs.rawValue < rhs.rawValue }

    var label: String {
        switch self {
        case .low: "Basse"
        case .normal: "Normale"
        case .high: "Haute"
        case .urgent: "Urgente"
        }
    }
}

/// Moment préféré de la journée pour une tâche.
enum DayWindow: String, Codable, CaseIterable, Sendable {
    case anytime, morning, afternoon, evening, workHours, afterWork

    var label: String {
        switch self {
        case .anytime: "N'importe quand"
        case .morning: "Le matin"
        case .afternoon: "L'après-midi"
        case .evening: "Le soir"
        case .workHours: "Pendant le travail"
        case .afterWork: "Après le travail"
        }
    }

    /// Bornes de la fenêtre, en minutes depuis minuit.
    func range(_ p: DayPreferences) -> (start: Int, end: Int) {
        switch self {
        case .anytime: (p.dayStart, p.dayEnd)
        case .morning: (p.dayStart, 12 * 60)
        case .afternoon: (12 * 60, 18 * 60)
        case .evening: (18 * 60, p.dayEnd)
        case .workHours: (p.workStart, p.workEnd)
        case .afterWork: (p.workEnd, p.dayEnd)
        }
    }
}

/// Réglages de la journée type (minutes depuis minuit).
struct DayPreferences: Codable, Sendable, Equatable {
    var dayStart: Int = 8 * 60
    var dayEnd: Int = 21 * 60
    var workStart: Int = 9 * 60
    var workEnd: Int = 18 * 60
    /// Jours travaillés, numérotés comme `Calendar` : 1 = dimanche … 7 = samedi.
    var workdays: Set<Int> = [2, 3, 4, 5, 6]
}

/// Intervalle de temps [start, end[.
struct TimeRange: Sendable, Equatable, Hashable {
    var start: Date
    var end: Date

    var minutes: Int { max(0, Int(end.timeIntervalSince(start) / 60)) }

    func overlaps(_ other: TimeRange) -> Bool { start < other.end && other.start < end }

    func contains(_ other: TimeRange) -> Bool { other.start >= start && other.end <= end }
}

/// Une tâche, vue par le moteur.
struct EngineTask: Sendable, Identifiable, Equatable {
    let id: UUID
    var title: String
    /// Durée estimée, en minutes.
    var duration: Int
    var priority: TaskPriority = .normal
    var deadline: Date?
    /// Tâche à heure fixe : elle n'est jamais déplacée (son heure est `plannedStart`).
    var isFixed: Bool = false
    /// Heure acceptée par l'utilisateur (ou heure fixe).
    var plannedStart: Date?
    var window: DayWindow = .anytime
    var dependsOn: [UUID] = []
    var isDone: Bool = false
    var startedAt: Date?
    var createdAt: Date = .distantPast
    /// Rang dans les « 3 priorités du jour » (1, 2 ou 3), sinon `nil`. Passe avant tout le reste.
    var focusRank: Int?
}

/// Un rendez-vous, toujours fixe.
struct EngineEvent: Sendable, Identifiable, Equatable {
    let id: UUID
    var title: String
    var start: Date
    var end: Date
    /// Temps de trajet à réserver avant le rendez-vous, en minutes.
    var travelBefore: Int = 0
}

/// Ce que le moteur doit planifier : une journée.
struct ScheduleRequest: Sendable {
    /// N'importe quel instant du jour à planifier.
    var day: Date
    var now: Date
    var tasks: [EngineTask]
    var events: [EngineEvent]
    var preferences: DayPreferences
    var calendar: Calendar
}

/// Un bloc placé dans la journée.
struct ScheduledBlock: Sendable, Identifiable, Equatable {
    enum Kind: Sendable, Equatable { case event, task }

    let id: UUID
    let kind: Kind
    let title: String
    let start: Date
    let end: Date
    let isFixed: Bool
    let isDone: Bool

    var range: TimeRange { TimeRange(start: start, end: end) }
    var minutes: Int { range.minutes }
}

/// Pourquoi une tâche n'a pas trouvé de place.
enum UnplacedReason: Sendable, Equatable {
    /// Plus assez de temps libre dans la journée (ou dans sa fenêtre).
    case noRoom
    /// La tâche attend une autre tâche qui n'est pas encore placée ni faite.
    case waitingFor(String)
    /// La fenêtre choisie (le matin, par exemple) est déjà passée.
    case windowPassed
}

struct UnplacedTask: Sendable, Equatable, Identifiable {
    let taskID: UUID
    let title: String
    let duration: Int
    let reason: UnplacedReason

    var id: UUID { taskID }
}

/// Résultat du moteur pour une journée.
struct DaySchedule: Sendable {
    /// Rendez-vous et tâches placées, dans l'ordre chronologique.
    var blocks: [ScheduledBlock]
    var unplaced: [UnplacedTask]
    /// Créneaux libres restants (à partir de maintenant pour aujourd'hui).
    var freeSlots: [TimeRange]
    /// Bornes de la journée (heures de début et de fin réglées).
    var dayRange: TimeRange
    /// Heure de début retenue pour chaque tâche flexible placée.
    var plannedStarts: [UUID: Date]

    var freeMinutes: Int { freeSlots.reduce(0) { $0 + $1.minutes } }
}
