import SwiftUI

/// Un élément de la journée (relevé / planning).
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

    var minutes: Int { max(0, Int(end.timeIntervalSince(start) / 60)) }
}

/// Construit la journée à partir du planning calculé par le moteur.
@MainActor
enum TimelineBuilder {
    static func entries(day: Date, proposal: Proposal, store: PlannerStore, includeFree: Bool = true) -> [TimelineEntry] {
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
        if includeFree {
            for slot in proposal.schedule.freeSlots where slot.minutes >= 15 {
                result.append(TimelineEntry(id: "f-\(slot.start.timeIntervalSince1970)", kind: .free(slot),
                                            start: slot.start, end: slot.end))
            }
        }
        return result.sorted { $0.start == $1.start ? $0.id < $1.id : $0.start < $1.start }
    }
}

/// La journée en relevé : heure, icône à la couleur du client, titre, montant de temps, case à cocher.
struct DayTimelineView: View {
    let entries: [TimelineEntry]
    let now: Date
    let onToggle: (PlanTask) -> Void
    let onOpenTask: (PlanTask) -> Void
    let onOpenEvent: (PlanEvent) -> Void
    @Environment(PlannerStore.self) private var store

    var body: some View {
        VStack(spacing: 0) {
            ForEach(entries) { entry in
                row(entry)
                if entry.id != entries.last?.id {
                    Divider().overlay(DS.Palette.hairline).padding(.leading, 104)
                }
            }
        }
        .animation(DS.Motion.spring, value: entries.map(\.id))
    }

    @ViewBuilder
    private func row(_ entry: TimelineEntry) -> some View {
        switch entry.kind {
        case .task(let task):
            let client = store.client(for: task)
            LedgerRow(time: entry.start, symbol: task.category.symbol,
                      tint: store.color(of: client) ?? task.category.tint,
                      title: task.title, meta: taskMeta(task, client: client, entry: entry),
                      amount: task.isDone ? Fmt.signed(-(task.actualMinutes ?? task.durationMinutes))
                                          : Fmt.signed(-entry.minutes),
                      amountColor: DS.Palette.text, isDone: task.isDone,
                      isRunning: task.startedAt != nil && !task.isDone, needsAttention: entry.needsAttention,
                      check: { onToggle(task) }, open: { onOpenTask(task) })
        case .event(let event):
            let client = store.client(for: event)
            let running = entry.start <= now && entry.end > now
            LedgerRow(time: entry.start, symbol: event.isImported ? "envelope" : event.category.symbol,
                      tint: store.color(of: client) ?? event.category.tint,
                      title: event.title, meta: eventMeta(event, client: client, entry: entry, running: running),
                      amount: Fmt.signed(-(entry.minutes + event.travelMinutes)), amountColor: DS.Palette.text,
                      isDone: entry.end <= now, isRunning: running, needsAttention: false,
                      check: nil, open: { onOpenEvent(event) })
        case .free(let slot):
            LedgerRow(time: slot.start, symbol: "plus", tint: DS.Palette.positive, title: "Temps libre",
                      meta: "jusqu'à \(Fmt.time(slot.end))", amount: Fmt.signed(slot.minutes),
                      amountColor: DS.Palette.positive, isDone: false, isRunning: false, needsAttention: false,
                      check: nil, open: nil)
        }
    }

    private func taskMeta(_ task: PlanTask, client: PlanClient?, entry: TimelineEntry) -> String {
        var parts: [String] = []
        if let client { parts.append(client.name) }
        if entry.needsAttention {
            parts.append("prévue à \(Fmt.time(entry.start)) · à replacer")
        } else if task.startedAt != nil && !task.isDone {
            parts.append("en cours · encore \(Fmt.duration(max(0, Int(entry.end.timeIntervalSince(now) / 60))))")
        } else {
            parts.append(task.isDone ? "fait" : "tâche")
        }
        if let rank = store.isFocus(task) ? task.focusRank : nil { parts.append("priorité \(rank)") }
        if task.isFixed { parts.append("fixe") }
        return parts.joined(separator: " · ")
    }

    private func eventMeta(_ event: PlanEvent, client: PlanClient?, entry: TimelineEntry, running: Bool) -> String {
        var parts: [String] = []
        if let client { parts.append(client.name) }
        if running {
            parts.append("en cours · encore \(Fmt.duration(Int(entry.end.timeIntervalSince(now) / 60)))")
        } else {
            parts.append("\(Fmt.time(entry.start)) – \(Fmt.time(entry.end))")
        }
        if event.travelMinutes > 0 { parts.append("trajet \(Fmt.duration(event.travelMinutes))") }
        if event.isImported { parts.append("Outlook") }
        return parts.joined(separator: " · ")
    }
}

/// Ligne de relevé : heure, icône, texte, montant, case.
struct LedgerRow: View {
    let time: Date?
    let symbol: String
    let tint: Color
    let title: String
    let meta: String
    let amount: String
    let amountColor: Color
    let isDone: Bool
    let isRunning: Bool
    let needsAttention: Bool
    let check: (() -> Void)?
    let open: (() -> Void)?

    @ScaledMetric(relativeTo: .body) private var timeWidth: CGFloat = 46

    var body: some View {
        HStack(spacing: DS.Space.m) {
            if let time {
                Text(Fmt.time(time))
                    .font(.system(.footnote, weight: isRunning ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(isRunning ? DS.Palette.text : DS.Palette.textSecondary)
                    .frame(width: timeWidth, alignment: .leading)
            }
            Button {
                open?()
            } label: {
                HStack(spacing: DS.Space.m) {
                    CapsuleIcon(symbol: symbol, tint: tint, highlighted: isRunning, dimmed: isDone)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(.body, weight: .medium))
                            .foregroundStyle(isDone ? DS.Palette.textTertiary : DS.Palette.text)
                            .strikethrough(isDone && check != nil, color: DS.Palette.textTertiary)
                            .multilineTextAlignment(.leading)
                        Text(meta)
                            .font(.dsMicro)
                            .foregroundStyle(needsAttention || isRunning ? DS.Palette.negative : DS.Palette.textSecondary)
                    }
                    Spacer(minLength: DS.Space.s)
                    Text(amount)
                        .font(.system(.subheadline).monospacedDigit())
                        .foregroundStyle(isDone ? DS.Palette.textTertiary : amountColor)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(open == nil)
            if let check {
                CheckBox(isOn: isDone, tint: tint, label: "Marquer « \(title) » comme faite", action: check)
                    .padding(.trailing, -8)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
    }
}
