import SwiftUI

/// Accueil « Solde » : le temps qu'il te reste aujourd'hui, à qui il est promis, tes 3 priorités,
/// la prochaine action et le relevé du jour.
struct BalanceView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        let day = store.today
        let proposal = store.proposal(for: day)
        let budget = store.budget(for: day)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xxl - 4) {
                    header

                    BalanceHero(budget: budget, store: store) {
                        router.present(.adjust(day: day, reorder: false))
                    }

                    if !store.overdueTasks.isEmpty {
                        OverdueBanner(count: store.overdueTasks.count) {
                            for task in store.overdueTasks { store.move(task, to: day) }
                        }
                    }

                    if !proposal.significantChanges.isEmpty {
                        AdjustBanner(count: proposal.significantChanges.count, overdrawn: budget.balance < 0) {
                            router.present(.adjust(day: day, reorder: false))
                        }
                    }

                    FocusSection()

                    NowCard(recommendation: store.recommendation()) { action in
                        switch action {
                        case .start(let id): if let task = store.task(id: id) { store.start(task) }
                        case .finish(let id): if let task = store.task(id: id) { store.toggleDone(task) }
                        case .none: break
                        }
                    }

                    let entries = TimelineBuilder.entries(day: day, proposal: proposal, store: store)
                    VStack(alignment: .leading, spacing: DS.Space.s) {
                        SectionLabel(text: "Relevé du jour", trailing: entries.isEmpty ? nil : "\(entries.count) lignes")
                        if entries.isEmpty {
                            Text("Rien de prévu aujourd'hui. Touche + pour ajouter une tâche : MyDay lui trouve une place.")
                                .font(.dsCallout)
                                .foregroundStyle(DS.Palette.textSecondary)
                        } else {
                            DayTimelineView(entries: entries, now: store.now,
                                            onToggle: { store.toggleDone($0) },
                                            onOpenTask: { router.present(.editTask($0.id)) },
                                            onOpenEvent: { router.present(.editEvent($0.id)) })
                        }
                    }

                    DeadlinesSection(tasks: upcomingDeadlines) { router.present(.editTask($0.id)) }
                }
                .padding(.horizontal, DS.Space.screen)
                .padding(.top, DS.Space.s)
                .padding(.bottom, 140)
            }
            .scrollIndicators(.hidden)
            .background(ScreenBackground())
            .toolbar(.hidden, for: .navigationBar)
        }
        .task(id: day) { store.placeNewTasks(on: day) }
    }

    private var header: some View {
        HStack(spacing: DS.Space.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.capitalized(Fmt.longDay(store.now)))
                    .font(.dsCallout)
                    .foregroundStyle(DS.Palette.textSecondary)
                if !store.firstName.isEmpty {
                    Text("\(greeting), \(store.firstName)")
                        .font(.dsCaption)
                        .foregroundStyle(DS.Palette.textTertiary)
                }
            }
            Spacer()
            let followUps = store.clientsToFollowUp.count
            if followUps > 0 {
                Button {
                    router.tab = .clients
                } label: {
                    Tag(text: followUps == 1 ? "1 relance" : "\(followUps) relances")
                }
                .buttonStyle(.plain)
            }
            Button {
                router.present(.brief)
            } label: {
                Image(systemName: "newspaper")
                    .font(.system(.subheadline, weight: .medium))
                    .foregroundStyle(DS.Palette.text)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(DS.Palette.fill))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Le point du jour")
            Button {
                router.present(.settings)
            } label: {
                Group {
                    if let initial = store.firstName.first {
                        Text(String(initial).uppercased()).font(.system(.subheadline, weight: .semibold))
                    } else {
                        Image(systemName: "gearshape").font(.system(.subheadline, weight: .medium))
                    }
                }
                .foregroundStyle(DS.Palette.onGold)
                .frame(width: 36, height: 36)
                .background(Circle().fill(RadialGradient(colors: [DS.Palette.goldLight, DS.Palette.gold, DS.Palette.goldDeep],
                                                         center: UnitPoint(x: 0.3, y: 0.25), startRadius: 0, endRadius: 32)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Réglages")
        }
    }

    private var greeting: String {
        switch store.calendar.component(.hour, from: store.now) {
        case 5..<12: "Bonjour"
        case 12..<18: "Bon après-midi"
        default: "Bonsoir"
        }
    }

    /// Échéances des 7 prochains jours (et celles déjà dépassées), non faites.
    private var upcomingDeadlines: [PlanTask] {
        let limit = store.calendar.date(byAdding: .day, value: 8, to: store.today) ?? store.today
        return store.tasks
            .filter { !$0.isDone && $0.deadline != nil && $0.deadline! < limit }
            .sorted { $0.deadline! < $1.deadline! }
            .prefix(5)
            .map { $0 }
    }
}

/// « Il te reste 2 h 40, dont 1 h 15 promises à Leroy » + barre du jour.
private struct BalanceHero: View {
    let budget: DayBudget
    let store: PlannerStore
    let onOverdrawn: () -> Void

    var body: some View {
        let overdrawn = budget.balance < 0
        let groups = clientGroups

        VStack(alignment: .leading, spacing: DS.Space.l) {
            VStack(alignment: .leading, spacing: DS.Space.xs) {
                Text(overdrawn ? "Tu es à découvert de" : "Il te reste")
                    .font(.dsCallout)
                    .foregroundStyle(DS.Palette.textSecondary)
                HeroNumber(text: Fmt.balance(budget.balance), color: overdrawn ? DS.Palette.negative : DS.Palette.text)
                    .accessibilityLabel(overdrawn ? "À découvert de \(Fmt.duration(-budget.balance))"
                                                  : "Il te reste \(Fmt.duration(budget.balance))")
                sentence(groups: groups, overdrawn: overdrawn)
                    .font(.dsBody)
                    .foregroundStyle(DS.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if overdrawn {
                    Button("Revenir dans le vert", action: onOverdrawn)
                        .buttonStyle(PillButtonStyle(prominent: true, height: 34))
                        .padding(.top, DS.Space.xs)
                }
            }

            VStack(alignment: .leading, spacing: DS.Space.s) {
                SegmentBar(segments: segments(groups))
                legend(groups)
            }
        }
        .animation(DS.Motion.spring, value: budget.balance)
    }

    /// Temps réservé par client (les plus gros d'abord).
    private var clientGroups: [ClientShare] {
        budget.reservedByGroup.compactMap { key, minutes -> ClientShare? in
            guard let client = store.client(id: key), minutes > 0 else { return nil }
            return ClientShare(client: client, minutes: minutes)
        }
        .sorted { $0.minutes > $1.minutes }
    }

    private func sentence(groups: [ClientShare], overdrawn: Bool) -> Text {
        if overdrawn {
            return Text("\(Fmt.duration(budget.unplaced)) de tâches ne tiennent plus avant \(Fmt.time(store.dayEndToday)).")
        }
        guard let first = groups.first else {
            return Text("d'ici \(Fmt.time(store.dayEndToday)), sur \(Fmt.duration(budget.total))")
        }
        let firstColor = store.color(of: first.client) ?? DS.Palette.text
        var text = Text("dont ")
            + Text("\(Fmt.duration(first.minutes)) promises à \(first.client.name)").foregroundStyle(firstColor).bold()
        if groups.count > 1 {
            let second = groups[1]
            text = text + Text(" et \(Fmt.duration(second.minutes)) à \(second.client.name)")
        }
        return text
    }

    private func segments(_ groups: [ClientShare]) -> [SegmentBar.Segment] {
        var result = [SegmentBar.Segment(id: "spent", value: budget.spent, color: DS.Palette.track)]
        var clientsTotal = 0
        for group in groups {
            clientsTotal += group.minutes
            result.append(.init(id: group.client.id.uuidString, value: group.minutes,
                                color: store.color(of: group.client) ?? DS.Palette.slate))
        }
        result.append(.init(id: "other", value: max(0, budget.reserved - clientsTotal), color: DS.Palette.slate.opacity(0.55)))
        result.append(.init(id: "free", value: max(0, budget.free), color: DS.Palette.textTertiary, hatched: true))
        return result
    }

    private func legend(_ groups: [ClientShare]) -> some View {
        FlowRow(spacing: DS.Space.m) {
            LegendItem(color: DS.Palette.textTertiary, text: "Passé \(Fmt.duration(budget.spent))")
            ForEach(Array(groups.prefix(4))) { group in
                LegendItem(color: store.color(of: group.client) ?? DS.Palette.slate, text: group.client.name)
            }
            if budget.reserved - groups.reduce(0, { $0 + $1.minutes }) > 0 {
                LegendItem(color: DS.Palette.slate.opacity(0.55), text: "Autres")
            }
            LegendItem(color: nil, text: "Libre \(Fmt.duration(max(0, budget.free)))")
        }
    }
}

/// Temps promis à un client.
private struct ClientShare: Identifiable {
    let client: PlanClient
    let minutes: Int
    var id: UUID { client.id }
}

private struct LegendItem: View {
    let color: Color?
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            if let color { Circle().fill(color).frame(width: 8, height: 8) }
            Text(text)
        }
        .font(.dsMicro)
        .foregroundStyle(DS.Palette.textSecondary)
    }
}

/// Rangée qui passe à la ligne quand la place manque.
struct FlowRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { x = 0; y += lineHeight + 6; lineHeight = 0 }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: proposal.width ?? maxX, height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, lineHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX { x = bounds.minX; y += lineHeight + 6; lineHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}

/// « Mes 3 priorités » : numérotées, rattachées à leur client, cochables.
private struct FocusSection: View {
    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        let focus = store.focusTasks(on: store.today)
        let candidates = store.tasks(on: store.today).filter { !$0.isDone && !store.isFocus($0) }
            + store.tasks.filter { $0.day == nil && !$0.isDone }

        VStack(alignment: .leading, spacing: DS.Space.xs) {
            SectionLabel(text: "Mes 3 priorités", trailing: focus.isEmpty ? nil : "\(focus.filter(\.isDone).count) sur \(focus.count)")
            ForEach(focus) { task in
                FocusRow(task: task)
                if task.id != focus.last?.id || focus.count < 3 { Divider().overlay(DS.Palette.hairline) }
            }
            if focus.count < 3 {
                Menu {
                    if candidates.isEmpty {
                        Text("Aucune tâche à choisir")
                    }
                    ForEach(candidates.prefix(12)) { task in
                        Button(task.title) { store.addToFocus(task) }
                    }
                    Divider()
                    Button("Nouvelle tâche…") { router.present(.capture(day: store.today, clientID: nil)) }
                } label: {
                    HStack(spacing: DS.Space.m) {
                        Text("\(focus.count + 1)")
                            .font(.system(.title2, weight: .light))
                            .foregroundStyle(DS.Palette.textTertiary)
                            .frame(width: 20)
                        Text(focus.isEmpty ? "Choisis ce qui compte le plus aujourd'hui" : "Ajouter une priorité")
                            .font(.dsCallout)
                            .foregroundStyle(DS.Palette.textSecondary)
                        Spacer()
                        Image(systemName: "plus.circle").foregroundStyle(DS.Palette.textSecondary)
                    }
                    .padding(.vertical, DS.Space.s)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct FocusRow: View {
    let task: PlanTask
    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        let client = store.client(for: task)
        let color = store.color(of: client) ?? DS.Palette.textSecondary
        HStack(spacing: DS.Space.m) {
            Text("\(task.focusRank ?? 0)")
                .font(.system(.title2, weight: .light))
                .foregroundStyle(DS.Palette.textTertiary)
                .frame(width: 20)
            Button {
                router.present(.editTask(task.id))
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title)
                        .font(.system(.body, weight: .medium))
                        .foregroundStyle(task.isDone ? DS.Palette.textTertiary : DS.Palette.text)
                        .strikethrough(task.isDone, color: DS.Palette.textTertiary)
                    Text(meta(client: client))
                        .font(.dsMicro)
                        .foregroundStyle(task.isDone ? DS.Palette.textTertiary : color)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            CheckBox(isOn: task.isDone, tint: client == nil ? DS.Palette.gold : color,
                     label: "Marquer « \(task.title) » comme faite") { store.toggleDone(task) }
                .padding(.trailing, -8)
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button("Retirer des priorités", systemImage: "star.slash") { store.removeFromFocus(task) }
        }
    }

    private func meta(client: PlanClient?) -> String {
        var parts: [String] = []
        if let client { parts.append(client.name) }
        if let start = task.plannedStart { parts.append(Fmt.time(start)) }
        parts.append(Fmt.duration(task.durationMinutes))
        if task.isDone { parts.append("faite") }
        return parts.joined(separator: " · ")
    }
}

/// « Maintenant » : une seule action conseillée, avec sa raison.
private struct NowCard: View {
    let recommendation: Recommendation?
    let onAction: (Recommendation.Action) -> Void

    var body: some View {
        if let recommendation {
            HStack(alignment: .center, spacing: DS.Space.m) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Maintenant").font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
                    Text(recommendation.headline).font(.system(.body, weight: .semibold))
                    Text(recommendation.reason)
                        .font(.dsCaption)
                        .foregroundStyle(DS.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: DS.Space.s)
                switch recommendation.action {
                case .start:
                    Button("Go") { onAction(recommendation.action) }
                        .buttonStyle(PillButtonStyle(prominent: true))
                        .accessibilityLabel("Commencer « \(recommendation.headline) »")
                case .finish:
                    Button("Terminé") { onAction(recommendation.action) }
                        .buttonStyle(PillButtonStyle(prominent: true))
                case .none:
                    EmptyView()
                }
            }
            .dsCard()
            .animation(DS.Motion.spring, value: recommendation)
        }
    }
}

struct AdjustBanner: View {
    let count: Int
    var overdrawn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Space.m) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(.body, weight: .semibold))
                    .foregroundStyle(DS.Palette.negative)
                VStack(alignment: .leading, spacing: 2) {
                    Text(overdrawn ? "Ta journée ne tient plus" : "Ta journée a changé")
                        .font(.dsHeadline).foregroundStyle(DS.Palette.text)
                    Text(count == 1 ? "1 tâche à replacer · voir la proposition"
                         : "\(count) tâches à replacer · voir la proposition")
                        .font(.dsCaption).foregroundStyle(DS.Palette.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(DS.Palette.textTertiary)
            }
            .dsCard(tint: DS.Palette.negative)
        }
        .buttonStyle(.plain)
    }
}

private struct OverdueBanner: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        HStack(spacing: DS.Space.m) {
            Image(systemName: "clock.badge.exclamationmark").foregroundStyle(DS.Palette.negative)
            Text(count == 1 ? "1 tâche des jours passés n'est pas faite."
                 : "\(count) tâches des jours passés ne sont pas faites.")
                .font(.dsCallout)
                .foregroundStyle(DS.Palette.text)
            Spacer()
            Button("Aujourd'hui", action: action)
                .buttonStyle(PillButtonStyle(height: 32))
        }
        .dsCard(padding: DS.Space.m + 2)
    }
}

private struct DeadlinesSection: View {
    let tasks: [PlanTask]
    let open: (PlanTask) -> Void
    @Environment(PlannerStore.self) private var store

    var body: some View {
        if !tasks.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                SectionLabel(text: "Échéances proches")
                ForEach(tasks) { task in
                    Button { open(task) } label: {
                        HStack(spacing: DS.Space.m) {
                            Circle().fill(store.color(of: store.client(for: task)) ?? DS.Palette.textTertiary)
                                .frame(width: 8, height: 8)
                            Text(task.title).font(.dsBody).foregroundStyle(DS.Palette.text)
                            Spacer()
                            Text(deadlineText(task))
                                .font(.system(.footnote, weight: .semibold))
                                .foregroundStyle(isLate(task) ? DS.Palette.negative : DS.Palette.textSecondary)
                        }
                        .padding(.vertical, DS.Space.s)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func isLate(_ task: PlanTask) -> Bool {
        guard let deadline = task.deadline else { return false }
        return store.calendar.startOfDay(for: deadline) <= store.today
    }

    private func deadlineText(_ task: PlanTask) -> String {
        guard let deadline = task.deadline else { return "" }
        if store.calendar.startOfDay(for: deadline) < store.today { return "dépassée" }
        return Fmt.relativeDay(deadline, now: store.now, calendar: store.calendar)
    }
}
