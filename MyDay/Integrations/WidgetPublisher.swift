import Foundation
import WidgetKit

/// Prépare le résumé de la journée pour les widgets et applique les priorités cochées depuis un widget.
@MainActor
enum WidgetPublisher {
    /// Applique les coches faites dans le widget « 3 priorités ».
    static func applyPendingToggles(store: PlannerStore) {
        let pending = SharedStore.pendingToggles()
        guard !pending.isEmpty else { return }
        for (id, done) in pending {
            if let task = store.task(id: id), task.isDone != done { store.toggleDone(task) }
        }
        SharedStore.clearPending()
    }

    /// Met à jour le résumé ; les widgets ne sont rafraîchis que s'il a changé.
    static func publish(store: PlannerStore, hideDetails: Bool) {
        let day = store.today
        let request = store.request(for: day)
        let schedule = Scheduler.plan(request)

        let blocks: [WidgetSnapshot.Block] = schedule.blocks.compactMap { block in
            switch block.kind {
            case .event:
                guard let event = store.event(id: block.id) else { return nil }
                let client = store.client(for: event)
                return WidgetSnapshot.Block(title: block.title, start: block.start, end: block.end, isEvent: true,
                                            isDone: false, travelMinutes: event.travelMinutes,
                                            clientName: client?.name, colorIndex: client?.colorIndex)
            case .task:
                let client = store.task(id: block.id).flatMap { store.client(for: $0) }
                return WidgetSnapshot.Block(title: block.title, start: block.start, end: block.end, isEvent: false,
                                            isDone: block.isDone, travelMinutes: 0,
                                            clientName: client?.name, colorIndex: client?.colorIndex)
            }
        }

        let focus: [WidgetSnapshot.Focus] = store.focusTasks(on: day).map { task in
            let client = store.client(for: task)
            var parts: [String] = []
            if let client { parts.append(client.name) }
            if let start = task.plannedStart, !task.isDone { parts.append(Fmt.time(start)) }
            parts.append(task.isDone ? "faite" : Fmt.duration(task.durationMinutes))
            return WidgetSnapshot.Focus(id: task.id, rank: task.focusRank ?? 0, title: task.title, isDone: task.isDone,
                                        clientName: client?.name, colorIndex: client?.colorIndex,
                                        meta: parts.joined(separator: " · "))
        }

        let snapshot = WidgetSnapshot(
            dayStart: schedule.dayRange.start, dayEnd: schedule.dayRange.end, blocks: blocks,
            freeSlots: schedule.freeSlots.map { WidgetSnapshot.Slot(start: $0.start, end: $0.end) },
            unplacedMinutes: schedule.unplaced.reduce(0) { $0 + $1.duration },
            focus: focus, followUps: store.clientsToFollowUp.count, hideDetails: hideDetails)

        if SharedStore.save(snapshot) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
