import Foundation
import SwiftData

/// Une tâche enregistrée sur l'iPhone (SwiftData).
/// Toutes les propriétés ont une valeur par défaut et aucune n'est unique :
/// c'est ce qu'exige CloudKit pour la future synchronisation iCloud.
@Model
final class PlanTask {
    var id: UUID = UUID()
    var title: String = ""
    var notes: String = ""
    var durationMinutes: Int = 30
    var priorityRaw: Int = 1
    var deadline: Date?
    /// Jour prévu (début de journée). `nil` = pas encore de jour.
    var day: Date?
    /// Heure acceptée (ou heure fixe si `isFixed`).
    var plannedStart: Date?
    var isFixed: Bool = false
    var windowRaw: String = "anytime"
    var categoryRaw: String = "personal"
    var recurrenceRaw: String = "none"
    var dependsOnIDs: [UUID] = []
    var isDone: Bool = false
    var doneAt: Date?
    var startedAt: Date?
    /// Tâche abandonnée lors du bilan du soir : elle disparaît des listes sans être effacée.
    var isDropped: Bool = false
    var createdAt: Date = Date()

    init(title: String, durationMinutes: Int = 30, day: Date? = nil) {
        self.title = title
        self.durationMinutes = durationMinutes
        self.day = day
    }

    var priority: TaskPriority {
        get { TaskPriority(rawValue: priorityRaw) ?? .normal }
        set { priorityRaw = newValue.rawValue }
    }

    var window: DayWindow {
        get { DayWindow(rawValue: windowRaw) ?? .anytime }
        set { windowRaw = newValue.rawValue }
    }

    var category: TaskCategory {
        get { TaskCategory(rawValue: categoryRaw) ?? .personal }
        set { categoryRaw = newValue.rawValue }
    }

    var recurrence: Recurrence {
        get { Recurrence(rawValue: recurrenceRaw) ?? .none }
        set { recurrenceRaw = newValue.rawValue }
    }

    /// Vue de la tâche pour le moteur de planification.
    var engine: EngineTask {
        EngineTask(id: id, title: title, duration: max(5, durationMinutes), priority: priority, deadline: deadline,
                   isFixed: isFixed, plannedStart: plannedStart, window: window, dependsOn: dependsOnIDs,
                   isDone: isDone, startedAt: startedAt, createdAt: createdAt)
    }
}

/// Un rendez-vous saisi dans MyDay (le calendrier Apple viendra en phase 4).
@Model
final class PlanEvent {
    var id: UUID = UUID()
    var title: String = ""
    var start: Date = Date()
    var end: Date = Date()
    /// Trajet à prévoir avant le rendez-vous, en minutes.
    var travelMinutes: Int = 0
    var categoryRaw: String = "meeting"
    var notes: String = ""
    var createdAt: Date = Date()

    init(title: String, start: Date, end: Date) {
        self.title = title
        self.start = start
        self.end = end
    }

    var category: TaskCategory {
        get { TaskCategory(rawValue: categoryRaw) ?? .meeting }
        set { categoryRaw = newValue.rawValue }
    }

    var engine: EngineEvent {
        EngineEvent(id: id, title: title, start: start, end: max(start, end), travelBefore: max(0, travelMinutes))
    }
}
