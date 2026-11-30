import SwiftUI

/// Un élément de la frise de la journée.
struct TimelineEntry: Identifiable {
    enum Kind {
        case task(PlanTask)
        case event(PlanEvent)
        case free(TimeRange)
    }

    let id: String
    let kind: Kind
    let start: Date
    let end: Date
    /// La tâche n'est plus à sa place : une proposition attend l'accord de l'utilisateur.
    var needsAttention = false
}

/// Construit la frise à partir du planning calculé par le moteur.
@MainActor
enum TimelineBuilder {
    static func entries(day: Date, proposal: Proposal, store: PlannerStore) -> [TimelineEntry] {
        let pending = Dictionary(proposal.significantChanges.map { ($0.taskID, $0) }, uniquingKeysWith: { a, _ in a })
        var result: [TimelineEntry] = []

        for block in proposal.schedule.blocks {
            switch block.kind {
            case .event:
                guard let event = store.event(id: block.id) else { continue }
                result.append(TimelineEntry(id: "e-\(block.id)", kind: .event(event), start: block.start, end: block.end))
            case .task:
                guard pending[block.id] == nil, let task = store.task(id: block.id) else { continue }
                result.append(TimelineEntry(id: "t-\(block.id)", kind: .task(task), start: block.start, end: block.end))
            }
        }
        // Tâches en attente d'une décision : affichées à leur ancienne place, signalées.
        for change in pending.values {
            guard let task = store.task(id: change.taskID), let old = task.plannedStart else { continue }
            result.append(TimelineEntry(id: "t-\(task.id)", kind: .task(task), start: old,
                                        end: old.addingTimeInterval(TimeInterval(task.durationMinutes * 60)),
                                        needsAttention: true))
        }
        // Créneaux libres d'au moins 15 min.
        for slot in proposal.schedule.freeSlots where slot.minutes >= 15 {
            result.append(TimelineEntry(id: "f-\(slot.start.timeIntervalSince1970)", kind: .free(slot),
                                        start: slot.start, end: slot.end))
        }
        return result.sorted { $0.start == $1.start ? $0.id < $1.id : $0.start < $1.start }
    }
}

/// Frise verticale : heure, pastille dont la hauteur suit la durée, texte, case à cocher.
struct DayTimelineView: View {
    let entries: [TimelineEntry]
    let now: Date
    let onToggle: (PlanTask) -> Void
    let onOpenTask: (PlanTask) -> Void
    let onOpenEvent: (PlanEvent) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(entries) { entry in
                row(entry)
                    .transition(.opacity.combined(with: .move(edge: .leading)))
            }
        }
        .animation(DS.Motion.spring, value: entries.map(\.id))
    }

    @ViewBuilder
    private func row(_ entry: TimelineEntry) -> some View {
        switch entry.kind {
        case .task(let task):
            TimelineItemRow(time: entry.start, end: entry.end, now: now, title: task.title,
                            symbol: task.category.symbol, tint: task.category.tint,
                            meta: taskMeta(task, entry), isDone: task.isDone, isFixed: task.isFixed,
                            isRunning: task.startedAt != nil && !task.isDone, needsAttention: entry.needsAttention,
                            check: { onToggle(task) }, open: { onOpenTask(task) })
        case .event(let event):
            TimelineItemRow(time: entry.start, end: entry.end, now: now, title: event.title,
                            symbol: event.category.symbol, tint: event.category.tint,
                            meta: eventMeta(event, entry), isDone: false, isFixed: true,
                            isRunning: entry.start <= now && entry.end > now, needsAttention: false,
                            check: nil, open: { onOpenEvent(event) })
        case .free(let slot):
            FreeSlotRow(slot: slot)
        }
    }

    private func taskMeta(_ task: PlanTask, _ entry: TimelineEntry) -> String {
        if entry.needsAttention { return "Prévue à \(Fmt.time(entry.start)) · à replacer" }
        if task.startedAt != nil && !task.isDone {
            let left = max(0, Int(entry.end.timeIntervalSince(now) / 60))
            return "En cours · encore \(Fmt.duration(left))"
        }
        var text = "\(Fmt.time(entry.start)) – \(Fmt.time(entry.end)) (\(Fmt.duration(task.durationMinutes)))"
        if task.recurrence != .none { text += " · répétée" }
        return text
    }

    private func eventMeta(_ event: PlanEvent, _ entry: TimelineEntry) -> String {
        if entry.start <= now && entry.end > now {
            return "En cours · encore \(Fmt.duration(Int(entry.end.timeIntervalSince(now) / 60)))"
        }
        var text = "\(Fmt.time(entry.start)) – \(Fmt.time(entry.end))"
        if event.travelMinutes > 0 {
            text += " · partir à \(Fmt.time(entry.start.addingTimeInterval(TimeInterval(-event.travelMinutes * 60))))"
        }
        return text
    }
}

private struct TimelineItemRow: View {
    let time: Date
    let end: Date
    let now: Date
    let title: String
    let symbol: String
    let tint: Color
    let meta: String
    let isDone: Bool
    let isFixed: Bool
    let isRunning: Bool
    let needsAttention: Bool
    let check: (() -> Void)?
    let open: () -> Void

    @ScaledMetric(relativeTo: .body) private var timeWidth: CGFloat = 46

    private var capsuleHeight: CGFloat {
        let minutes = CGFloat(max(0, end.timeIntervalSince(time) / 60))
        return min(120, max(50, minutes * 1.25))
    }

    var body: some View {
        HStack(alignment: .center, spacing: DS.Space.m) {
            Text(Fmt.time(time))
                .font(.system(.footnote, weight: isRunning ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(isRunning ? DS.Palette.text : DS.Palette.textSecondary)
                .frame(width: timeWidth, alignment: .leading)

            ZStack {
                Rectangle().fill(DS.Palette.track).frame(width: 2)
                CapsuleIcon(symbol: symbol, tint: tint, height: capsuleHeight, highlighted: isRunning, dimmed: isDone)
                    .padding(.vertical, 6)
            }
            .frame(width: 50)

            Button(action: open) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(meta)
                        .font(.dsMicro)
                        .foregroundStyle(needsAttention || isRunning ? DS.Palette.warning : DS.Palette.textSecondary)
                    Text(title)
                        .font(.system(.body, weight: isRunning ? .semibold : .medium))
                        .foregroundStyle(isDone ? DS.Palette.textTertiary : DS.Palette.text)
                        .strikethrough(isDone, color: DS.Palette.textTertiary)
                        .multilineTextAlignment(.leading)
                    if isFixed {
                        Label("Fixe", systemImage: "lock.fill")
                            .font(.dsMicro)
                            .foregroundStyle(DS.Palette.textTertiary)
                            .labelStyle(.titleAndIcon)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let check {
                CheckBox(isOn: isDone, tint: tint, label: "Marquer « \(title) » comme faite", action: check)
            } else {
                Spacer().frame(width: 44)
            }
        }
        .frame(minHeight: capsuleHeight + 12)
        .accessibilityElement(children: .contain)
    }
}

private struct FreeSlotRow: View {
    let slot: TimeRange
    @ScaledMetric(relativeTo: .body) private var timeWidth: CGFloat = 46

    var body: some View {
        HStack(spacing: DS.Space.m) {
            Text(Fmt.time(slot.start))
                .font(.system(.footnote).monospacedDigit())
                .foregroundStyle(DS.Palette.textTertiary)
                .frame(width: timeWidth, alignment: .leading)
            ZStack {
                Rectangle().fill(DS.Palette.track).frame(width: 2)
                Circle().fill(DS.Palette.background)
                    .overlay(Circle().strokeBorder(DS.Palette.track, lineWidth: 2))
                    .frame(width: 10, height: 10)
            }
            .frame(width: 50)
            Label("\(Fmt.duration(slot.minutes)) libre", systemImage: "clock")
                .font(.dsCaption)
                .foregroundStyle(DS.Palette.textSecondary)
            Spacer()
        }
        .frame(minHeight: 46)
        .accessibilityElement(children: .combine)
    }
}
