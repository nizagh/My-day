import SwiftUI

/// Écran principal : salutation, avancement, « Et maintenant ? », frise du jour, échéances.
struct TodayView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        let day = store.today
        let proposal = store.proposal(for: day)
        let todays = store.tasks(on: day)
        let done = todays.filter(\.isDone).count

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xxl - 4) {
                    TodayHeader(greeting: greeting, name: store.firstName, date: Fmt.longDay(store.now),
                                done: done, total: todays.count) {
                        router.present(.settings)
                    }

                    WeekStrip(selected: day, today: day, calendar: store.calendar,
                              dots: { store.dotColors(on: $0) },
                              onSelect: { selected in
                                  if !store.calendar.isDate(selected, inSameDayAs: day) { router.showPlanning(selected) }
                              })

                    if !store.overdueTasks.isEmpty {
                        OverdueBanner(count: store.overdueTasks.count) {
                            for task in store.overdueTasks { store.move(task, to: day) }
                        }
                    }

                    if !proposal.significantChanges.isEmpty {
                        AdjustBanner(count: proposal.significantChanges.count) {
                            router.present(.adjust(day: day, reorder: false))
                        }
                    }

                    NextActionCard(recommendation: store.recommendation()) { action in
                        switch action {
                        case .start(let id): if let task = store.task(id: id) { store.start(task) }
                        case .finish(let id): if let task = store.task(id: id) { store.toggleDone(task) }
                        case .none: break
                        }
                    } onAdd: {
                        router.present(.capture(day: nil))
                    }

                    let entries = TimelineBuilder.entries(day: day, proposal: proposal, store: store)
                    if entries.isEmpty {
                        EmptyDayView()
                    } else {
                        DayTimelineView(entries: entries, now: store.now,
                                        onToggle: { store.toggleDone($0) },
                                        onOpenTask: { router.present(.editTask($0.id)) },
                                        onOpenEvent: { router.present(.editEvent($0.id)) })
                    }

                    DeadlinesSection(tasks: upcomingDeadlines, now: store.now, calendar: store.calendar) {
                        router.present(.editTask($0.id))
                    }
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

    private var greeting: String {
        let hour = store.calendar.component(.hour, from: store.now)
        switch hour {
        case 5..<12: return "Bonjour"
        case 12..<18: return "Bon après-midi"
        default: return "Bonsoir"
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

private struct TodayHeader: View {
    let greeting: String
    let name: String
    let date: String
    let done: Int
    let total: Int
    let onProfile: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            HStack(alignment: .top) {
                ScreenTitle(title: name.isEmpty ? greeting : "\(greeting), \(name)",
                            subtitle: total == 0 ? Fmt.capitalized(date)
                                : "\(Fmt.capitalized(date)) · \(done) sur \(total) faites")
                Spacer(minLength: DS.Space.m)
                Button(action: onProfile) {
                    Group {
                        if let initial = name.first {
                            Text(String(initial).uppercased()).font(.system(.title3, weight: .semibold))
                        } else {
                            Image(systemName: "person").font(.system(.body, weight: .medium))
                        }
                    }
                    .foregroundStyle(DS.Palette.onGold)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(RadialGradient(colors: [DS.Palette.goldLight, DS.Palette.gold, DS.Palette.goldDeep],
                                                             center: UnitPoint(x: 0.3, y: 0.25), startRadius: 0,
                                                             endRadius: 40)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Réglages")
            }
            if total > 0 {
                ProgressView(value: Double(done), total: Double(total))
                    .progressViewStyle(.linear)
                    .tint(DS.Palette.gold)
                    .accessibilityLabel("Avancement du jour")
                    .accessibilityValue("\(done) sur \(total)")
            }
        }
    }
}

/// Carte « Et maintenant ? » : une seule recommandation, avec sa raison.
private struct NextActionCard: View {
    let recommendation: Recommendation?
    let onAction: (Recommendation.Action) -> Void
    let onAdd: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s + 2) {
            HStack {
                Label {
                    Text("Et maintenant ?").font(.dsTitleSmall)
                } icon: {
                    Image(systemName: "arrow.right").foregroundStyle(DS.Palette.accentText)
                }
                Spacer()
                if let recommendation {
                    switch recommendation.action {
                    case .start:
                        Button("Commencer") { onAction(recommendation.action) }
                            .buttonStyle(PillButtonStyle(prominent: true, height: 32))
                    case .finish:
                        Button("Terminé") { onAction(recommendation.action) }
                            .buttonStyle(PillButtonStyle(prominent: true, height: 32))
                    case .none:
                        EmptyView()
                    }
                } else {
                    Button("Ajouter", action: onAdd)
                        .buttonStyle(PillButtonStyle(prominent: true, height: 32))
                }
            }
            if let recommendation {
                VStack(alignment: .leading, spacing: 2) {
                    Text(recommendation.headline).font(.system(.title3, weight: .semibold))
                    if !recommendation.detail.isEmpty {
                        Text(recommendation.detail).font(.dsCaption).foregroundStyle(DS.Palette.textSecondary)
                    }
                }
                Text(recommendation.reason)
                    .font(.dsCallout)
                    .foregroundStyle(DS.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Rien d'urgent pour l'instant. Ajoute une tâche, MyDay lui trouvera une place.")
                    .font(.dsCallout)
                    .foregroundStyle(DS.Palette.textSecondary)
            }
        }
        .padding(DS.Space.l + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.tint(DS.Palette.gold.opacity(0.10)),
                     in: .rect(cornerRadius: DS.Radius.card + 2, style: .continuous))
        .animation(DS.Motion.spring, value: recommendation)
    }
}

struct AdjustBanner: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Space.m) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(.body, weight: .semibold))
                    .foregroundStyle(DS.Palette.warning)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ta journée a changé").font(.dsHeadline).foregroundStyle(DS.Palette.text)
                    Text(count == 1 ? "1 tâche à replacer · voir la proposition"
                         : "\(count) tâches à replacer · voir la proposition")
                        .font(.dsCaption).foregroundStyle(DS.Palette.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(DS.Palette.textTertiary)
            }
            .dsCard(padding: DS.Space.l)
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                .strokeBorder(DS.Palette.warning.opacity(0.4), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct OverdueBanner: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        HStack(spacing: DS.Space.m) {
            Image(systemName: "clock.badge.exclamationmark").foregroundStyle(DS.Palette.warning)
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

private struct EmptyDayView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("Ta journée est libre").font(.dsTitleSmall)
            Text("Touche + pour ajouter une tâche ou un rendez-vous. MyDay la place dans un créneau libre.")
                .font(.dsCallout)
                .foregroundStyle(DS.Palette.textSecondary)
        }
        .dsCard()
    }
}

private struct DeadlinesSection: View {
    let tasks: [PlanTask]
    let now: Date
    let calendar: Calendar
    let open: (PlanTask) -> Void

    var body: some View {
        if !tasks.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                SectionLabel(text: "Échéances proches")
                VStack(spacing: 0) {
                    ForEach(tasks) { task in
                        Button { open(task) } label: {
                            HStack(spacing: DS.Space.m) {
                                CapsuleIcon(symbol: task.category.symbol, tint: task.category.tint, width: 34, height: 34)
                                Text(task.title).font(.dsBody).foregroundStyle(DS.Palette.text)
                                Spacer()
                                Text(deadlineText(task))
                                    .font(.system(.footnote, weight: .semibold))
                                    .foregroundStyle(isLate(task) ? DS.Palette.warning : DS.Palette.textSecondary)
                            }
                            .padding(.vertical, DS.Space.s + 2)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if task.id != tasks.last?.id { Divider().overlay(DS.Palette.hairline) }
                    }
                }
                .dsCard(padding: DS.Space.l)
            }
        }
    }

    private func isLate(_ task: PlanTask) -> Bool {
        guard let deadline = task.deadline else { return false }
        return calendar.startOfDay(for: deadline) <= calendar.startOfDay(for: now)
    }

    private func deadlineText(_ task: PlanTask) -> String {
        guard let deadline = task.deadline else { return "" }
        if calendar.startOfDay(for: deadline) < calendar.startOfDay(for: now) { return "dépassée" }
        return Fmt.relativeDay(deadline, now: now, calendar: calendar)
    }
}
