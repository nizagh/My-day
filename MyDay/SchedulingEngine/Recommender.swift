import Foundation

/// Recommandation de la carte « Et maintenant ? ».
struct Recommendation: Sendable, Equatable {
    enum Action: Sendable, Equatable {
        /// Commencer cette tâche maintenant.
        case start(UUID)
        /// Terminer la tâche en cours.
        case finish(UUID)
        /// Rien à faire tout de suite (rendez-vous en cours, par exemple).
        case none
    }

    var headline: String
    var detail: String
    var reason: String
    var action: Action
}

/// Fournit la prochaine action conseillée.
/// Aujourd'hui : des règles (`RuleRecommender`). Plus tard, un service d'IA facultatif pourra
/// proposer sa propre implémentation, sans changer le moteur ni les écrans.
protocol Recommender: Sendable {
    func recommend(schedule: DaySchedule, request: ScheduleRequest) -> Recommendation?
}

struct RuleRecommender: Recommender {
    /// Une tâche qui commence dans moins de ce délai est « à faire maintenant ».
    var soonMinutes = 15

    func recommend(schedule: DaySchedule, request: ScheduleRequest) -> Recommendation? {
        let now = request.now
        let tasks = Dictionary(request.tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let upcomingEvent = schedule.blocks.first { $0.kind == .event && $0.start > now }

        // 1. Une tâche est en cours : la terminer.
        if let running = request.tasks.first(where: { $0.startedAt != nil && !$0.isDone }) {
            var reason = "Commencée à \(Fmt.time(running.startedAt!))."
            if let event = upcomingEvent { reason += " Ensuite : « \(event.title) » à \(Fmt.time(event.start))." }
            return Recommendation(headline: running.title, detail: "En cours · \(Fmt.duration(running.duration)) prévues",
                                  reason: reason, action: .finish(running.id))
        }

        let nextTaskBlock = schedule.blocks.first { $0.kind == .task && !$0.isDone && $0.end > now }

        // 2. Un rendez-vous est en cours : annoncer la suite.
        if let current = schedule.blocks.first(where: { $0.kind == .event && $0.start <= now && $0.end > now }) {
            guard let next = nextTaskBlock else { return nil }
            let task = tasks[next.id]
            return Recommendation(headline: next.title, detail: detail(task, block: next, request: request),
                                  reason: "Juste après « \(current.title) » (fin à \(Fmt.time(current.end))), à \(Fmt.time(next.start)).",
                                  action: .none)
        }

        // 3. La prochaine tâche prévue commence maintenant ou très bientôt.
        if let next = nextTaskBlock, next.start <= now.addingTimeInterval(TimeInterval(soonMinutes * 60)) {
            let task = tasks[next.id]
            var reason = "Prévue à \(Fmt.time(next.start))."
            if let event = upcomingEvent { reason += " Il te reste du temps avant « \(event.title) » (\(Fmt.time(event.start)))." }
            return Recommendation(headline: next.title, detail: detail(task, block: next, request: request),
                                  reason: reason, action: .start(next.id))
        }

        // 4. Du temps libre maintenant : la tâche la plus urgente qui tient dans ce créneau.
        if let gap = schedule.freeSlots.first(where: { $0.start <= now.addingTimeInterval(TimeInterval(Scheduler.step * 60)) }) {
            let fitting = request.tasks
                .filter { !$0.isDone && !$0.isFixed && $0.duration <= gap.minutes }
                .sorted(by: Scheduler.isMoreUrgent)
            if let best = fitting.first {
                var reason = "Tu as \(Fmt.duration(gap.minutes)) de libre"
                if let event = upcomingEvent, event.start <= gap.end.addingTimeInterval(60) {
                    reason += " avant « \(event.title) » (\(Fmt.time(event.start)))"
                }
                reason += "."
                if let rank = best.focusRank {
                    reason += " C'est ta priorité n° \(rank) du jour."
                } else if let deadline = best.deadline {
                    reason += " Son échéance est \(Fmt.relativeDay(deadline, now: now, calendar: request.calendar))."
                } else if best.priority >= .high {
                    reason += " C'est ta tâche la plus prioritaire."
                }
                return Recommendation(headline: best.title, detail: detail(best, block: nil, request: request),
                                      reason: reason, action: .start(best.id))
            }
        }

        // 5. Sinon : la prochaine étape de la journée.
        if let next = nextTaskBlock {
            let task = tasks[next.id]
            return Recommendation(headline: next.title, detail: detail(task, block: next, request: request),
                                  reason: "Prochaine tâche prévue, à \(Fmt.time(next.start)).", action: .start(next.id))
        }
        return nil
    }

    private func detail(_ task: EngineTask?, block: ScheduledBlock?, request: ScheduleRequest) -> String {
        var parts: [String] = []
        if let task { parts.append(Fmt.duration(task.duration)) } else if let block { parts.append(Fmt.duration(block.minutes)) }
        if let deadline = task?.deadline {
            parts.append("échéance \(Fmt.relativeDay(deadline, now: request.now, calendar: request.calendar))")
        }
        return parts.joined(separator: " · ")
    }
}
