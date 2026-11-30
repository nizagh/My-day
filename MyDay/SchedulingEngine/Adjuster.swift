import Foundation

/// Un changement proposé pour une tâche, avec sa raison.
struct ScheduleChange: Sendable, Identifiable, Equatable {
    enum Kind: Sendable, Equatable {
        /// Nouvelle tâche placée dans un créneau libre : rien n'est déplacé, appliqué sans demander.
        case placed(at: Date)
        /// Tâche déjà prévue qui change d'heure dans la journée.
        case moved(from: Date, to: Date)
        /// Tâche qui ne tient plus : proposée pour un autre jour.
        case postponed(from: Date?, toDay: Date)
    }

    let taskID: UUID
    let title: String
    let duration: Int
    let kind: Kind
    /// Explication lisible du changement.
    let reason: String

    var id: UUID { taskID }

    /// Un changement important demande toujours l'accord de l'utilisateur.
    var isSignificant: Bool {
        if case .placed = kind { return false }
        return true
    }
}

/// Proposition de nouvelle journée : ce qui change, pourquoi, et le planning obtenu.
struct Proposal: Sendable {
    var changes: [ScheduleChange]
    var schedule: DaySchedule

    var significantChanges: [ScheduleChange] { changes.filter(\.isSignificant) }
    var silentChanges: [ScheduleChange] { changes.filter { !$0.isSignificant } }
}

/// Compare le planning accepté par l'utilisateur au planning recalculé et explique les écarts.
/// Ne touche jamais aux rendez-vous ni aux tâches fixes.
enum Adjuster {
    /// - Parameters:
    ///   - reorder: `true` pour « Réorganiser » : le moteur repart de zéro et propose le meilleur ordre.
    ///   - nextDay: jour proposé pour ce qui ne tient plus (le lendemain, en général).
    static func propose(_ request: ScheduleRequest, reorder: Bool = false, nextDay: Date) -> Proposal {
        var planned = request
        if reorder {
            planned.tasks = request.tasks.map { task in
                var t = task
                if !t.isFixed && !t.isDone && t.startedAt == nil { t.plannedStart = nil }
                return t
            }
        }
        let schedule = Scheduler.plan(planned)
        let horizon = Scheduler.horizonStart(request: request, dayRange: schedule.dayRange)
        var changes: [ScheduleChange] = []

        for task in request.tasks where !task.isFixed && !task.isDone {
            let old = task.plannedStart
            if let new = schedule.plannedStarts[task.id] {
                guard let old else {
                    changes.append(ScheduleChange(taskID: task.id, title: task.title, duration: task.duration,
                                                  kind: .placed(at: new),
                                                  reason: "Placée dans un créneau libre à \(Fmt.time(new))."))
                    continue
                }
                if old != new {
                    changes.append(ScheduleChange(taskID: task.id, title: task.title, duration: task.duration,
                                                  kind: .moved(from: old, to: new),
                                                  reason: moveReason(task, old: old, new: new, request: request,
                                                                     horizon: horizon, reorder: reorder)))
                }
            } else if let missing = schedule.unplaced.first(where: { $0.taskID == task.id }) {
                changes.append(ScheduleChange(taskID: task.id, title: task.title, duration: task.duration,
                                              kind: .postponed(from: old, toDay: nextDay),
                                              reason: postponeReason(task, missing.reason, request: request,
                                                                     nextDay: nextDay)))
            }
        }
        changes.sort { lhs, rhs in
            func key(_ c: ScheduleChange) -> Date {
                switch c.kind {
                case .placed(let at): return at
                case .moved(_, let to): return to
                case .postponed(let from, _): return from ?? .distantFuture
                }
            }
            return key(lhs) < key(rhs)
        }
        return Proposal(changes: changes, schedule: schedule)
    }

    // MARK: - Raisons

    static func moveReason(_ task: EngineTask, old: Date, new: Date, request: ScheduleRequest,
                           horizon: Date, reorder: Bool) -> String {
        let oldRange = TimeRange(start: old, end: old.addingTimeInterval(TimeInterval(task.duration * 60)))
        let direction = new > old ? "Décalée" : "Avancée"
        if old < horizon {
            return "Le créneau prévu à \(Fmt.time(old)) est passé : \(direction.lowercased()) à \(Fmt.time(new))."
        }
        if let event = request.events.first(where: {
            TimeRange(start: $0.start.addingTimeInterval(TimeInterval(-$0.travelBefore * 60)), end: $0.end)
                .overlaps(oldRange)
        }) {
            return "Chevauchait « \(event.title) » (jusqu'à \(Fmt.time(event.end))). \(direction) à \(Fmt.time(new))."
        }
        if let fixed = request.tasks.first(where: { other in
            guard other.isFixed, other.id != task.id, let s = other.plannedStart else { return false }
            return TimeRange(start: s, end: s.addingTimeInterval(TimeInterval(other.duration * 60))).overlaps(oldRange)
        }) {
            return "Chevauchait « \(fixed.title) », qui est fixe. \(direction) à \(Fmt.time(new))."
        }
        if reorder {
            if let deadline = task.deadline {
                return "Échéance \(Fmt.relativeDay(deadline, now: request.now, calendar: request.calendar)) : "
                    + "\(direction.lowercased()) à \(Fmt.time(new)) pour passer dans le bon ordre."
            }
            return "\(direction) à \(Fmt.time(new)) pour laisser passer les tâches plus urgentes."
        }
        return "\(direction) à \(Fmt.time(new)) pour que la journée tienne."
    }

    static func postponeReason(_ task: EngineTask, _ reason: UnplacedReason, request: ScheduleRequest,
                               nextDay: Date) -> String {
        let day = Fmt.relativeDay(nextDay, now: request.now, calendar: request.calendar)
        switch reason {
        case .waitingFor(let other):
            return "Elle attend « \(other) », qui n'a pas de place aujourd'hui. Proposée pour \(day)."
        case .windowPassed:
            return "Le moment choisi (\(task.window.label.lowercased())) est passé. Proposée pour \(day)."
        case .noRoom:
            if let deadline = task.deadline,
               request.calendar.startOfDay(for: deadline) <= request.calendar.startOfDay(for: request.day) {
                return "Attention : son échéance est aujourd'hui, mais il ne reste pas \(Fmt.duration(task.duration)) "
                    + "de libre. À arbitrer : la reporter à \(day) ou libérer du temps."
            }
            let why = task.deadline == nil
                ? "elle n'a pas d'échéance"
                : "son échéance (\(Fmt.relativeDay(task.deadline!, now: request.now, calendar: request.calendar))) le permet"
            return "Plus assez de temps libre aujourd'hui, et \(why). Proposée pour \(day)."
        }
    }
}
