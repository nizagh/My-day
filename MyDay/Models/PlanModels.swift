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
    /// Client rattaché (portefeuille clients).
    var clientID: UUID?
    /// Rang dans les 3 priorités du jour (1 à 3), valable pour le jour `focusDay`.
    var focusRank: Int?
    var focusDay: Date?
    /// Temps réellement passé (de « Commencer » à « Terminé »), en minutes.
    var actualMinutes: Int?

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
                   isDone: isDone, startedAt: startedAt, createdAt: createdAt, focusRank: focusRankToday)
    }

    /// Rang de priorité, seulement s'il concerne le jour prévu de la tâche.
    var focusRankToday: Int? {
        guard let rank = focusRank, let focusDay, let day,
              Calendar.current.isDate(focusDay, inSameDayAs: day) else { return nil }
        return rank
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
    var clientID: UUID?
    /// « ics » pour un rendez-vous importé d'Outlook (lecture seule, remplacé à chaque actualisation).
    var source: String = "local"
    /// Identifiant de l'occurrence dans le calendrier d'origine.
    var externalID: String = ""
    /// Prolongation notée sur l'iPhone (« il dure plus longtemps »), en minutes.
    var extendedMinutes: Int = 0

    init(title: String, start: Date, end: Date) {
        self.title = title
        self.start = start
        self.end = end
    }

    var category: TaskCategory {
        get { TaskCategory(rawValue: categoryRaw) ?? .meeting }
        set { categoryRaw = newValue.rawValue }
    }

    var isImported: Bool { source == "ics" }

    var engine: EngineEvent {
        EngineEvent(id: id, title: title, start: start, end: max(start, end), travelBefore: max(0, travelMinutes))
    }
}

/// Un client du portefeuille.
@Model
final class PlanClient {
    var id: UUID = UUID()
    var name: String = ""
    var notes: String = ""
    /// Index dans la palette des couleurs clients.
    var colorIndex: Int = 0
    /// Relancer après ce nombre de jours sans contact.
    var followUpDays: Int = 10
    var lastContact: Date?
    var isFavorite: Bool = false
    var isArchived: Bool = false
    var createdAt: Date = Date()

    init(name: String, colorIndex: Int = 0) {
        self.name = name
        self.colorIndex = colorIndex
    }

    /// Initiales pour la pastille (« Dupont SA » → « DS »).
    var initials: String {
        let words = name.split { $0 == " " || $0 == "-" || $0 == "&" }.filter { !$0.isEmpty }
        let letters = words.prefix(2).compactMap(\.first).map { String($0).uppercased() }
        return letters.isEmpty ? "?" : letters.joined()
    }
}
