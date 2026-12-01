import Foundation

/// Le « budget de temps » d'une journée : ce qui est passé, ce qui est réservé, ce qui reste libre.
/// Tout vient du planning calculé : aucun chiffre n'est estimé à part.
struct DayBudget: Sendable, Equatable {
    /// Durée de la journée réglée (début → fin), en minutes.
    var total: Int
    /// Temps déjà écoulé dans la journée.
    var spent: Int
    /// Temps encore réservé (rendez-vous, trajets, tâches placées).
    var reserved: Int
    /// Temps encore libre.
    var free: Int
    /// Tâches de la journée qui n'ont plus de place.
    var unplaced: Int
    /// Temps réservé par groupe (identifiant de client, ou `nil` pour « sans client »).
    var reservedByGroup: [UUID?: Int]

    /// Solde : temps libre moins ce qui ne tient pas. Négatif = « à découvert ».
    var balance: Int { free - unplaced }
}

enum BudgetCalculator {
    /// - Parameter group: client d'un bloc (rendez-vous ou tâche), ou `nil`.
    static func budget(schedule: DaySchedule, request: ScheduleRequest, group: (ScheduledBlock) -> UUID?) -> DayBudget {
        let range = schedule.dayRange
        let horizon = Scheduler.horizonStart(request: request, dayRange: range)
        let total = range.minutes
        let spent = TimeRange(start: range.start, end: max(range.start, horizon)).minutes
        let free = schedule.freeMinutes
        let reserved = max(0, total - spent - free)

        var byGroup: [UUID?: Int] = [:]
        let rest = TimeRange(start: horizon, end: range.end)
        for block in schedule.blocks where !block.isDone && block.range.overlaps(rest) {
            let part = TimeRange(start: max(block.start, rest.start), end: min(block.end, rest.end)).minutes
            byGroup[group(block), default: 0] += part
        }
        let unplaced = schedule.unplaced.reduce(0) { $0 + $1.duration }
        return DayBudget(total: total, spent: spent, reserved: reserved, free: free, unplaced: unplaced,
                         reservedByGroup: byGroup)
    }
}

/// Ce qui permet de dire à quel point un client demande de l'attention aujourd'hui (radar).
struct ClientAttentionInput: Sendable, Equatable {
    /// Jours depuis le dernier contact (`nil` : jamais noté).
    var daysSinceContact: Int?
    /// Délai de relance choisi pour ce client.
    var followUpDays: Int
    var overdueTasks: Int
    var dueTodayTasks: Int
    var eventsToday: Int
    var openTasks: Int
}

enum ClientAttention {
    /// Score de 0 (calme) à 1 (urgent). Plus il est haut, plus le client est proche du centre du radar.
    static func score(_ input: ClientAttentionInput) -> Double {
        var score = 0.1
        if input.openTasks > 0 { score = max(score, min(0.5, 0.3 + 0.05 * Double(input.openTasks))) }
        if let days = input.daysSinceContact, input.followUpDays > 0 {
            let ratio = Double(days) / Double(input.followUpDays)
            score = max(score, ratio >= 1 ? 0.9 : 0.2 + 0.5 * ratio)
        }
        if input.eventsToday > 0 { score = max(score, 0.7) }
        if input.dueTodayTasks > 0 { score = max(score, 0.8) }
        if input.overdueTasks > 0 { score = 1 }
        return min(1, score)
    }

    /// Un client est à relancer quand le délai de relance est dépassé.
    static func needsFollowUp(_ input: ClientAttentionInput) -> Bool {
        guard let days = input.daysSinceContact else { return false }
        return days >= max(1, input.followUpDays)
    }

    static let urgentThreshold = 0.85
}

/// Temps prévu et temps passé, regroupés (par client par exemple).
struct TimeEntry: Sendable, Equatable {
    var group: UUID?
    /// Temps prévu (durée estimée ou durée du rendez-vous).
    var planned: Int
    /// Temps réellement passé, quand il est connu (tâche faite, rendez-vous passé).
    var actual: Int?
}

struct GroupTotals: Sendable, Equatable {
    var planned = 0
    var actual = 0
    /// Dépassement : temps passé au-delà du prévu, sur les éléments terminés.
    var overrun = 0
}

enum TimeReport {
    static func totals(_ entries: [TimeEntry]) -> [UUID?: GroupTotals] {
        var result: [UUID?: GroupTotals] = [:]
        for entry in entries {
            var totals = result[entry.group] ?? GroupTotals()
            totals.planned += entry.planned
            if let actual = entry.actual {
                totals.actual += actual
                totals.overrun += max(0, actual - entry.planned)
            }
            result[entry.group] = totals
        }
        return result
    }
}
