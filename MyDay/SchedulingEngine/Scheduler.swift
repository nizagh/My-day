import Foundation

/// Moteur de planification déterministe (règles, sans IA).
///
/// Règles, dans l'ordre :
/// 1. les rendez-vous et les tâches fixes ne bougent jamais (trajet compris) ;
/// 2. une tâche déjà placée par l'utilisateur garde sa place tant qu'elle est encore possible ;
/// 3. les autres sont placées par urgence : échéance la plus proche, puis priorité, puis ordre d'origine ;
/// 4. une tâche attend celles dont elle dépend ;
/// 5. chaque tâche reste dans sa fenêtre (matin, après le travail…) et dans les heures de la journée.
enum Scheduler {
    /// Granularité des placements, en minutes.
    static let step = 5

    static func plan(_ request: ScheduleRequest) -> DaySchedule {
        let cal = request.calendar
        let prefs = request.preferences
        let dayStart = cal.startOfDay(for: request.day)
        func at(_ minutes: Int) -> Date { dayStart.addingTimeInterval(TimeInterval(minutes * 60)) }

        let dayRange = TimeRange(start: at(prefs.dayStart), end: at(max(prefs.dayStart, prefs.dayEnd)))
        let horizon = horizonStart(request: request, dayRange: dayRange)

        var blocks: [ScheduledBlock] = []
        var busy: [TimeRange] = []

        // 1. Ce qui ne bouge jamais.
        for event in request.events {
            blocks.append(ScheduledBlock(id: event.id, kind: .event, title: event.title, start: event.start,
                                         end: max(event.start, event.end), isFixed: true, isDone: false))
            let travelStart = event.start.addingTimeInterval(TimeInterval(-max(0, event.travelBefore) * 60))
            busy.append(TimeRange(start: travelStart, end: max(event.start, event.end)))
        }
        for task in request.tasks where task.isFixed {
            guard let start = task.plannedStart else { continue }
            let range = TimeRange(start: start, end: start.addingTimeInterval(TimeInterval(task.duration * 60)))
            blocks.append(ScheduledBlock(id: task.id, kind: .task, title: task.title, start: range.start,
                                         end: range.end, isFixed: true, isDone: task.isDone))
            if !task.isDone { busy.append(range) }
        }
        // Tâches faites : affichées à leur place, elles ne réservent plus de temps.
        for task in request.tasks where task.isDone && !task.isFixed {
            guard let start = task.plannedStart else { continue }
            blocks.append(ScheduledBlock(id: task.id, kind: .task, title: task.title, start: start,
                                         end: start.addingTimeInterval(TimeInterval(task.duration * 60)),
                                         isFixed: false, isDone: true))
        }

        let byID = Dictionary(request.tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let flexible = request.tasks.filter { !$0.isFixed && !$0.isDone }

        // 2. Garder les places encore valables.
        var placed: [UUID: TimeRange] = [:]
        for task in flexible.sorted(by: { ($0.plannedStart ?? .distantFuture) < ($1.plannedStart ?? .distantFuture) }) {
            guard let start = task.plannedStart else { continue }
            let range = TimeRange(start: start, end: start.addingTimeInterval(TimeInterval(task.duration * 60)))
            let window = task.window.range(prefs)
            let windowRange = TimeRange(start: at(window.start), end: at(window.end))
            let inProgress = task.startedAt != nil && range.start <= request.now && range.end > request.now
            let fits = range.start >= horizon && range.end <= dayRange.end && windowRange.contains(range)
            let free = !busy.contains { $0.overlaps(range) }
            if inProgress || (fits && free) {
                placed[task.id] = range
                busy.append(range)
            }
        }
        // Une tâche gardée doit commencer après la fin de celles dont elle dépend.
        var changed = true
        while changed {
            changed = false
            for (id, range) in placed {
                guard let task = byID[id] else { continue }
                let blocked = task.dependsOn.contains { dep in
                    guard let depTask = byID[dep], !depTask.isDone else { return false }
                    guard let depRange = placed[dep] else { return true }
                    return depRange.end > range.start
                }
                if blocked && task.startedAt == nil {
                    placed[id] = nil
                    busy.removeAll { $0 == range }
                    changed = true
                }
            }
        }

        // 3. Placer le reste, du plus urgent au moins urgent.
        var queue = flexible.filter { placed[$0.id] == nil }.sorted(by: isMoreUrgent)
        var unplaced: [UnplacedTask] = []
        var unplacedIDs = Set<UUID>()

        while !queue.isEmpty {
            // Première tâche dont aucune dépendance n'attend encore son tour
            // (en cas de dépendances circulaires, on prend la première : elle sera signalée « en attente »).
            let pending = Set(queue.map(\.id))
            let index = queue.firstIndex { task in
                task.dependsOn.allSatisfy { !pending.contains($0) }
            } ?? 0
            let task = queue.remove(at: index)

            // Dépendance non satisfaite : la tâche attend.
            if let missing = task.dependsOn.first(where: { dep in
                guard let depTask = byID[dep], !depTask.isDone, !depTask.isFixed else { return false }
                return placed[dep] == nil
            }) {
                unplaced.append(UnplacedTask(taskID: task.id, title: task.title, duration: task.duration,
                                             reason: .waitingFor(byID[missing]?.title ?? "une autre tâche")))
                unplacedIDs.insert(task.id)
                continue
            }

            let window = task.window.range(prefs)
            let windowEnd = min(at(window.end), dayRange.end)
            var earliest = max(horizon, at(window.start))
            for dep in task.dependsOn {
                if let depRange = placed[dep] { earliest = max(earliest, depRange.end) }
                if let depTask = byID[dep], depTask.isFixed, let s = depTask.plannedStart, !depTask.isDone {
                    earliest = max(earliest, s.addingTimeInterval(TimeInterval(depTask.duration * 60)))
                }
            }

            if earliest >= windowEnd {
                let reason: UnplacedReason = task.window == .anytime ? .noRoom : .windowPassed
                unplaced.append(UnplacedTask(taskID: task.id, title: task.title, duration: task.duration, reason: reason))
                unplacedIDs.insert(task.id)
                continue
            }

            let duration = TimeInterval(task.duration * 60)
            let slot = gaps(in: TimeRange(start: earliest, end: windowEnd), busy: busy)
                .first { $0.end.timeIntervalSince($0.start) >= duration }
            if let slot {
                let range = TimeRange(start: slot.start, end: slot.start.addingTimeInterval(duration))
                placed[task.id] = range
                busy.append(range)
            } else {
                unplaced.append(UnplacedTask(taskID: task.id, title: task.title, duration: task.duration, reason: .noRoom))
                unplacedIDs.insert(task.id)
            }
        }

        for (id, range) in placed {
            guard let task = byID[id] else { continue }
            blocks.append(ScheduledBlock(id: id, kind: .task, title: task.title, start: range.start, end: range.end,
                                         isFixed: false, isDone: false))
        }
        blocks.sort { $0.start == $1.start ? $0.kind == .event && $1.kind == .task : $0.start < $1.start }

        let free = gaps(in: TimeRange(start: horizon, end: dayRange.end), busy: busy)
            .filter { $0.minutes >= step }

        return DaySchedule(blocks: blocks, unplaced: unplaced, freeSlots: free, dayRange: dayRange,
                           plannedStarts: placed.mapValues(\.start))
    }

    /// Ordre d'urgence : priorités du jour (1, 2, 3), puis échéance la plus proche, puis priorité,
    /// puis heure prévue, puis ancienneté.
    static func isMoreUrgent(_ a: EngineTask, _ b: EngineTask) -> Bool {
        let fa = a.focusRank ?? Int.max, fb = b.focusRank ?? Int.max
        if fa != fb { return fa < fb }
        let da = a.deadline ?? .distantFuture, db = b.deadline ?? .distantFuture
        if da != db { return da < db }
        if a.priority != b.priority { return a.priority > b.priority }
        let pa = a.plannedStart ?? .distantFuture, pb = b.plannedStart ?? .distantFuture
        if pa != pb { return pa < pb }
        if a.createdAt != b.createdAt { return a.createdAt < b.createdAt }
        return a.id.uuidString < b.id.uuidString
    }

    /// Début de la partie planifiable de la journée : maintenant (arrondi) pour aujourd'hui,
    /// le début de journée pour un jour à venir, la fin de journée pour un jour passé.
    static func horizonStart(request: ScheduleRequest, dayRange: TimeRange) -> Date {
        let cal = request.calendar
        let day = cal.startOfDay(for: request.day)
        let today = cal.startOfDay(for: request.now)
        if day > today { return dayRange.start }
        if day < today { return dayRange.end }
        let rounded = roundUp(request.now, minutes: step)
        return min(max(dayRange.start, rounded), dayRange.end)
    }

    static func roundUp(_ date: Date, minutes: Int) -> Date {
        let seconds = TimeInterval(minutes * 60)
        let value = (date.timeIntervalSinceReferenceDate / seconds).rounded(.up) * seconds
        return Date(timeIntervalSinceReferenceDate: value)
    }

    /// Trous libres dans `range`, une fois retirées les plages occupées.
    static func gaps(in range: TimeRange, busy: [TimeRange]) -> [TimeRange] {
        guard range.end > range.start else { return [] }
        var result: [TimeRange] = []
        var cursor = range.start
        for item in busy.sorted(by: { $0.start < $1.start }) where item.end > range.start && item.start < range.end {
            if item.start > cursor { result.append(TimeRange(start: cursor, end: item.start)) }
            cursor = max(cursor, item.end)
        }
        if cursor < range.end { result.append(TimeRange(start: cursor, end: range.end)) }
        return result
    }
}
