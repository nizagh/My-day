import SwiftUI

/// « Le point du jour » : la journée résumée comme une une, dans le thème de l'app.
/// Édition du matin (avant 16 h) ou du soir (avec accès au bilan).
struct BriefView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let day = store.today
        let schedule = store.schedule(for: day)
        let budget = store.budget(for: day)
        let focus = store.focusTasks(on: day)
        let isEvening = store.calendar.component(.hour, from: store.now) >= 16

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xl) {
                    VStack(alignment: .leading, spacing: DS.Space.xs) {
                        Text(isEvening ? "Édition du soir" : "Édition du matin")
                            .font(.system(.caption, weight: .semibold))
                            .tracking(0.8)
                            .foregroundStyle(DS.Palette.accentText)
                        Text("Le point du jour").font(.dsDisplay)
                        Text(Fmt.capitalized(Fmt.longDay(store.now)))
                            .font(.dsCallout).foregroundStyle(DS.Palette.textSecondary)
                    }

                    headline(focus: focus)

                    HStack(alignment: .top, spacing: DS.Space.s) {
                        weather(budget: budget)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Solde").font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
                            Text(Fmt.balance(budget.balance))
                                .font(.system(.title2, weight: .light).monospacedDigit())
                                .foregroundStyle(budget.balance < 0 ? DS.Palette.negative : DS.Palette.text)
                            Text(budget.balance < 0 ? "à découvert" : "libres aujourd'hui")
                                .font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .dsCard(padding: DS.Space.m)
                    }

                    agenda(schedule: schedule)
                    followUps
                    deadlines

                    if isEvening {
                        Button {
                            router.present(.evening)
                        } label: {
                            Label("Faire le bilan du soir", systemImage: "moon.stars")
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }
                }
                .padding(DS.Space.screen)
                .padding(.bottom, DS.Space.xxl)
            }
            .scrollIndicators(.hidden)
            .background(ScreenBackground())
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } }
            }
        }
        .presentationBackground(DS.Palette.background)
    }

    // MARK: - À la une

    @ViewBuilder
    private func headline(focus: [PlanTask]) -> some View {
        let top = focus.first { !$0.isDone }
        let rec = store.recommendation()
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("À la une").font(.system(.caption, weight: .semibold)).tracking(0.8)
                .foregroundStyle(DS.Palette.textSecondary)
            if let top {
                let client = store.client(for: top)
                Text(top.title).font(.system(.title, weight: .semibold))
                Text(topLine(top, client: client))
                    .font(.dsCallout).foregroundStyle(store.color(of: client) ?? DS.Palette.textSecondary)
            } else if let rec {
                Text(rec.headline).font(.system(.title, weight: .semibold))
                Text(rec.reason).font(.dsCallout).foregroundStyle(DS.Palette.textSecondary)
            } else if !focus.isEmpty {
                Text("Tes 3 priorités sont faites.").font(.system(.title, weight: .semibold))
            } else {
                Text("Journée libre").font(.system(.title, weight: .semibold))
                Text("Aucune priorité choisie. Tu peux en ajouter depuis l'accueil.")
                    .font(.dsCallout).foregroundStyle(DS.Palette.textSecondary)
            }
            if focus.count > 1 {
                ForEach(focus.dropFirst()) { task in
                    HStack(spacing: DS.Space.s) {
                        Text("\(task.focusRank ?? 0)").font(.system(.body, weight: .light)).foregroundStyle(DS.Palette.textTertiary)
                        Text(task.title).font(.dsCallout)
                            .foregroundStyle(task.isDone ? DS.Palette.textTertiary : DS.Palette.text)
                            .strikethrough(task.isDone)
                    }
                }
            }
        }
        .dsCard()
    }

    private func topLine(_ task: PlanTask, client: PlanClient?) -> String {
        var parts: [String] = ["Priorité n° \(task.focusRank ?? 1)"]
        if let client { parts.append(client.name) }
        if let start = task.plannedStart { parts.append("à \(Fmt.time(start))") }
        parts.append(Fmt.duration(task.durationMinutes))
        return parts.joined(separator: " · ")
    }

    // MARK: - Météo de la charge

    private func weather(budget: DayBudget) -> some View {
        let planned = budget.reserved + budget.unplaced
        let available = max(1, budget.total - budget.spent)
        let ratio = Double(planned) / Double(available)
        let (symbol, label): (String, String) = {
            if budget.unplaced > 0 { return ("cloud.bolt", "Orageux") }
            if ratio < 0.5 { return ("sun.max", "Dégagé") }
            if ratio < 0.8 { return ("cloud.sun", "Éclaircies") }
            return ("cloud", "Chargé")
        }()
        return VStack(alignment: .leading, spacing: 4) {
            Text("Météo de la charge").font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
            Label(label, systemImage: symbol).font(.system(.title3, weight: .medium))
                .foregroundStyle(budget.unplaced > 0 ? DS.Palette.negative : DS.Palette.text)
            Text("\(Fmt.duration(planned)) prévues sur \(Fmt.duration(available)) restantes")
                .font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCard(padding: DS.Space.m)
    }

    // MARK: - Agenda, relances, échéances

    @ViewBuilder
    private func agenda(schedule: DaySchedule) -> some View {
        let blocks = schedule.blocks.filter { $0.end > store.now }
        if !blocks.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                SectionLabel(text: "Agenda")
                ForEach(blocks.prefix(8)) { block in
                    HStack(alignment: .firstTextBaseline, spacing: DS.Space.m) {
                        Text(Fmt.time(block.start)).font(.system(.subheadline, weight: .semibold).monospacedDigit())
                            .frame(width: 50, alignment: .leading)
                        Circle().fill(color(of: block)).frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(block.title).font(.dsBody)
                            Text(blockMeta(block)).font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
                        }
                    }
                }
            }
        }
    }

    private func color(of block: ScheduledBlock) -> Color {
        switch block.kind {
        case .event: store.event(id: block.id).flatMap { store.color(of: store.client(for: $0)) } ?? DS.Palette.slate
        case .task: store.task(id: block.id).flatMap { store.color(of: store.client(for: $0)) } ?? DS.Palette.slate
        }
    }

    private func blockMeta(_ block: ScheduledBlock) -> String {
        var parts = [Fmt.duration(block.minutes)]
        if block.kind == .event, let event = store.event(id: block.id) {
            if let client = store.client(for: event) { parts.append(client.name) }
            if event.travelMinutes > 0 {
                parts.append("partir à \(Fmt.time(block.start.addingTimeInterval(TimeInterval(-event.travelMinutes * 60))))")
            }
        } else if let task = store.task(id: block.id), let client = store.client(for: task) {
            parts.append(client.name)
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var followUps: some View {
        let clients = store.clientsToFollowUp
        if !clients.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                SectionLabel(text: "À relancer")
                ForEach(clients) { client in
                    Button { router.showClient(client.id) } label: {
                        HStack(spacing: DS.Space.m) {
                            ClientAvatar(initials: client.initials, color: DS.Palette.client(client.colorIndex), size: 30)
                            Text(client.name).font(.dsBody).foregroundStyle(DS.Palette.text)
                            Spacer()
                            Text("\(store.daysSinceContact(client) ?? 0) j").font(.dsCaption.monospacedDigit())
                                .foregroundStyle(DS.Palette.negative)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var deadlines: some View {
        let tomorrowEnd = store.calendar.date(byAdding: .day, value: 2, to: store.today) ?? store.today
        let tasks = store.tasks.filter { !$0.isDone && ($0.deadline.map { $0 < tomorrowEnd } ?? false) }
            .sorted { ($0.deadline ?? .distantFuture) < ($1.deadline ?? .distantFuture) }
        if !tasks.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                SectionLabel(text: "Échéances")
                ForEach(tasks) { task in
                    HStack {
                        Text(task.title).font(.dsBody)
                        Spacer()
                        Text(Fmt.relativeDay(task.deadline ?? store.now, now: store.now, calendar: store.calendar))
                            .font(.dsCaption).foregroundStyle(DS.Palette.negative)
                    }
                }
            }
        }
    }
}
