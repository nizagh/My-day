import SwiftUI

/// « Journée ajustée » : MyDay propose un planning qui tient encore, explique ses choix,
/// et n'applique rien sans l'accord de l'utilisateur.
struct AdjustView: View {
    let day: Date
    let reorder: Bool

    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    /// Proposition figée à l'ouverture, pour que rien ne bouge pendant que l'utilisateur décide.
    @State private var proposal: Proposal?
    @State private var refused: Set<UUID> = []
    @State private var applied = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.l) {
                    VStack(alignment: .leading, spacing: DS.Space.s - 2) {
                        Text(reorder ? "Réorganiser" : "Journée ajustée").font(.dsTitle)
                        Text(subtitle).font(.dsCallout).foregroundStyle(DS.Palette.warning)
                    }

                    if let proposal {
                        let changes = proposal.significantChanges
                        if changes.isEmpty {
                            Text(reorder ? "Ta journée est déjà dans le meilleur ordre."
                                 : "Rien à changer : ta journée tient.")
                                .font(.dsBody)
                                .dsCard()
                        } else {
                            fixedSection
                            SectionLabel(text: changes.count == 1 ? "1 changement proposé" : "\(changes.count) changements proposés")
                            VStack(spacing: 0) {
                                ForEach(changes) { change in
                                    ChangeRow(change: change, task: store.task(id: change.taskID),
                                              isRefused: refused.contains(change.taskID), now: store.now,
                                              calendar: store.calendar,
                                              onAccept: { refused.remove(change.taskID) },
                                              onRefuse: { refused.insert(change.taskID) },
                                              onEdit: { router.present(.editTask(change.taskID)) })
                                    if change.id != changes.last?.id { Divider().overlay(DS.Palette.hairline) }
                                }
                            }
                            .dsCard(padding: 0)

                            let refusedMinutes = changes.filter { change in
                                if case .postponed = change.kind { return refused.contains(change.taskID) }
                                return false
                            }.reduce(0) { $0 + $1.duration }
                            let after = proposal.schedule.freeMinutes - refusedMinutes
                            HStack(alignment: .firstTextBaseline) {
                                Text("Solde après").font(.dsCallout).foregroundStyle(DS.Palette.textSecondary)
                                Spacer()
                                Text(Fmt.balance(after))
                                    .font(.system(.title, weight: .light).monospacedDigit())
                                    .foregroundStyle(after < 0 ? DS.Palette.negative : DS.Palette.positive)
                                    .contentTransition(.numericText())
                            }
                            .padding(.top, DS.Space.xs)
                            .animation(DS.Motion.spring, value: after)
                        }
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .padding(DS.Space.xl)
                .padding(.bottom, 100)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom) { footer }
            .background(DS.Palette.sheet)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
        .presentationBackground(DS.Palette.sheet)
        .presentationCornerRadius(34)
        .sensoryFeedback(.success, trigger: applied)
        .onAppear {
            if proposal == nil { proposal = store.proposal(for: day, reorder: reorder) }
        }
    }

    private var subtitle: String {
        if reorder { return "Le meilleur ordre selon tes échéances et priorités." }
        let lateEvent = store.events(on: day).first { event in
            event.end > store.now && event.start <= store.now
        }
        if let lateEvent { return "« \(lateEvent.title) » se termine à \(Fmt.time(lateEvent.end))." }
        return "Certaines tâches ne tiennent plus à leur place."
    }

    /// Ce qui ne bouge jamais ce jour-là.
    @ViewBuilder
    private var fixedSection: some View {
        let events = store.events(on: day).filter { $0.end > store.now }
        if !events.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                ForEach(events) { event in
                    HStack(spacing: DS.Space.m) {
                        CapsuleIcon(symbol: "lock.fill", tint: event.category.tint, width: 40, height: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(Fmt.time(event.start)) – \(Fmt.time(event.end)) · fixe")
                                .font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
                            Text(event.title).font(.dsHeadline)
                            Text("Non déplacé").font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
                        }
                    }
                    .dsCard(padding: DS.Space.m + 2)
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: DS.Space.m) {
            Button("Garder l'ancien") { dismiss() }
                .buttonStyle(PillButtonStyle(height: 52, fullWidth: true))
            Button(refused.isEmpty ? "Tout appliquer" : "Appliquer") {
                if let proposal {
                    withAnimation(DS.Motion.spring) { store.apply(proposal, refused: refused) }
                    applied += 1
                }
                dismiss()
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(proposal?.significantChanges.isEmpty ?? true)
        }
        .padding(.horizontal, DS.Space.xl)
        .padding(.vertical, DS.Space.m)
        .background(DS.Palette.sheet.opacity(0.94))
    }
}

private struct ChangeRow: View {
    let change: ScheduleChange
    let task: PlanTask?
    let isRefused: Bool
    let now: Date
    let calendar: Calendar
    let onAccept: () -> Void
    let onRefuse: () -> Void
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            HStack(spacing: DS.Space.m) {
                CapsuleIcon(symbol: task?.category.symbol ?? "circle", tint: task?.category.tint ?? DS.Palette.slate,
                            width: 40, height: 40, dimmed: isRefused)
                VStack(alignment: .leading, spacing: 2) {
                    timeLine.font(.dsMicro)
                    Text(change.title).font(.system(.body, weight: .medium))
                        .strikethrough(isRefused, color: DS.Palette.textTertiary)
                }
                Spacer()
                if isPostponed && !isRefused {
                    Text(Fmt.signed(change.duration))
                        .font(.system(.subheadline).monospacedDigit())
                        .foregroundStyle(DS.Palette.positive)
                }
                Text(isRefused ? "refusé" : kindLabel)
                    .font(.system(.caption, weight: .semibold))
                    .foregroundStyle(isPostponed && !isRefused ? DS.Palette.accentText : DS.Palette.textSecondary)
            }
            Text(change.reason)
                .font(.dsCaption)
                .foregroundStyle(DS.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: DS.Space.s) {
                Button("Accepter", action: onAccept)
                    .buttonStyle(PillButtonStyle(prominent: !isRefused, fullWidth: true))
                Button("Modifier", action: onEdit)
                    .buttonStyle(PillButtonStyle(fullWidth: true))
                Button("Refuser", action: onRefuse)
                    .buttonStyle(PillButtonStyle(prominent: isRefused, fullWidth: true))
            }
        }
        .padding(DS.Space.l)
        .background(isPostponed && !isRefused ? DS.Palette.positive.opacity(0.05) : .clear)
    }

    private var isPostponed: Bool {
        if case .postponed = change.kind { return true }
        return false
    }

    private var kindLabel: String {
        switch change.kind {
        case .placed: "placée"
        case .moved(let from, let to): to > from ? "décalée" : "avancée"
        case .postponed: "reportée"
        }
    }

    private var timeLine: Text {
        let muted = DS.Palette.textSecondary
        switch change.kind {
        case .placed(let at):
            return Text(Fmt.time(at)).foregroundStyle(muted)
        case .moved(let from, let to):
            return Text(Fmt.time(from)).strikethrough().foregroundStyle(muted)
                + Text("  →  ").foregroundStyle(muted)
                + Text(Fmt.time(to)).bold().foregroundStyle(DS.Palette.accentText)
                + Text(" · \(Fmt.duration(change.duration))").foregroundStyle(muted)
        case .postponed(let from, let toDay):
            let target = Fmt.relativeDay(toDay, now: now, calendar: calendar)
            let fromText = from.map { Text(Fmt.time($0)).strikethrough().foregroundStyle(muted) + Text("  →  ").foregroundStyle(muted) }
                ?? Text("")
            return fromText + Text(target).bold().foregroundStyle(DS.Palette.accentText)
        }
    }
}
