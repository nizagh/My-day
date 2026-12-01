import SwiftUI

/// Toutes les tâches, groupées : en retard, aujourd'hui, à venir, sans jour, faites.
struct TasksView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        let groups = groupedTasks

        NavigationStack {
            List {
                Section {
                    ScreenTitle(title: "Tâches", subtitle: subtitle)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: DS.Space.s, leading: DS.Space.screen, bottom: DS.Space.s,
                                                  trailing: DS.Space.screen))
                }

                if groups.allSatisfy({ $0.tasks.isEmpty }) {
                    Section {
                        VStack(alignment: .leading, spacing: DS.Space.s) {
                            Text("Aucune tâche").font(.dsTitleSmall)
                            Text("Touche + et écris par exemple « Acheter du lait demain après le travail ».")
                                .font(.dsCallout).foregroundStyle(DS.Palette.textSecondary)
                        }
                        .padding(.vertical, DS.Space.s)
                        .listRowBackground(DS.Palette.card)
                    }
                }

                ForEach(groups) { group in
                    if !group.tasks.isEmpty {
                        Section {
                            ForEach(group.tasks) { task in
                                TaskRow(task: task, now: store.now, calendar: store.calendar,
                                        onToggle: { store.toggleDone(task) },
                                        onOpen: { router.present(.editTask(task.id)) })
                                    .listRowBackground(DS.Palette.card)
                                    .contextMenu {
                                        if !task.isDone {
                                            if store.isFocus(task) {
                                                Button("Retirer des priorités", systemImage: "star.slash") { store.removeFromFocus(task) }
                                            } else {
                                                Button("Priorité du jour", systemImage: "star") { store.addToFocus(task) }
                                                    .disabled(store.focusTasks(on: store.today).count >= 3)
                                            }
                                            Button("Demain", systemImage: "arrow.turn.up.right") { store.move(task, to: tomorrow) }
                                        }
                                        Button("Supprimer", systemImage: "trash", role: .destructive) { store.delete(task) }
                                    }
                                    .swipeActions(edge: .trailing) {
                                        Button(role: .destructive) { store.delete(task) } label: {
                                            Label("Supprimer", systemImage: "trash")
                                        }
                                    }
                                    .swipeActions(edge: .leading) {
                                        if !task.isDone {
                                            Button { store.move(task, to: tomorrow) } label: {
                                                Label("Demain", systemImage: "arrow.turn.up.right")
                                            }
                                            .tint(DS.Palette.slate)
                                        }
                                    }
                            }
                        } header: {
                            Text(group.title).font(.system(.footnote, weight: .semibold))
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(ScreenBackground())
            .contentMargins(.bottom, 120, for: .scrollContent)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var tomorrow: Date {
        store.calendar.date(byAdding: .day, value: 1, to: store.today) ?? store.today
    }

    private var subtitle: String {
        let open = store.tasks.filter { !$0.isDone }.count
        return open == 0 ? "Tout est fait" : (open == 1 ? "1 à faire" : "\(open) à faire")
    }

    private var groupedTasks: [TaskGroup] {
        let cal = store.calendar
        let today = store.today
        let weekAgo = cal.date(byAdding: .day, value: -7, to: today) ?? today
        let open = store.tasks.filter { !$0.isDone }
        func dayOf(_ t: PlanTask) -> Date? { t.day.map { cal.startOfDay(for: $0) } }
        let byTime: (PlanTask, PlanTask) -> Bool = { a, b in
            let da = a.plannedStart ?? a.day ?? .distantFuture, db = b.plannedStart ?? b.day ?? .distantFuture
            return da == db ? Scheduler.isMoreUrgent(a.engine, b.engine) : da < db
        }
        return [
            TaskGroup(title: "En retard", tasks: open.filter { dayOf($0).map { $0 < today } ?? false }.sorted(by: byTime)),
            TaskGroup(title: "Aujourd'hui", tasks: open.filter { dayOf($0) == today }.sorted(by: byTime)),
            TaskGroup(title: "À venir", tasks: open.filter { dayOf($0).map { $0 > today } ?? false }.sorted(by: byTime)),
            TaskGroup(title: "Sans jour", tasks: open.filter { $0.day == nil }.sorted { Scheduler.isMoreUrgent($0.engine, $1.engine) }),
            TaskGroup(title: "Faites cette semaine", tasks: store.tasks.filter { $0.isDone && ($0.doneAt ?? .distantPast) >= weekAgo }
                .sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) })
        ]
    }
}

private struct TaskGroup: Identifiable {
    let title: String
    let tasks: [PlanTask]
    var id: String { title }
}

private struct TaskRow: View {
    @Environment(PlannerStore.self) private var store
    let task: PlanTask
    let now: Date
    let calendar: Calendar
    let onToggle: () -> Void
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: DS.Space.m) {
            Button(action: onOpen) {
                HStack(spacing: DS.Space.m) {
                    CapsuleIcon(symbol: task.category.symbol,
                                tint: store.color(of: store.client(for: task)) ?? task.category.tint,
                                width: 36, height: 36, dimmed: task.isDone)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.title)
                            .font(.dsBody)
                            .foregroundStyle(task.isDone ? DS.Palette.textTertiary : DS.Palette.text)
                            .strikethrough(task.isDone, color: DS.Palette.textTertiary)
                        Text(meta).font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
                    }
                    Spacer(minLength: 0)
                    if task.priority >= .high && !task.isDone {
                        Text(task.priority.label)
                            .font(.system(.caption, weight: .semibold))
                            .foregroundStyle(DS.Palette.warning)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(DS.Palette.warning.opacity(0.14)))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            CheckBox(isOn: task.isDone, tint: store.color(of: store.client(for: task)) ?? DS.Palette.positive, label: "Marquer « \(task.title) » comme faite",
                     action: onToggle)
        }
    }

    private var meta: String {
        var parts: [String] = []
        if store.isFocus(task), let rank = task.focusRank { parts.append("priorité \(rank)") }
        if let client = store.client(for: task) { parts.append(client.name) }
        parts.append(Fmt.duration(task.durationMinutes))
        if let start = task.plannedStart, !task.isDone {
            parts.append(task.isFixed ? "à \(Fmt.time(start)) (fixe)" : "à \(Fmt.time(start))")
        }
        if let day = task.day, !calendar.isDate(day, inSameDayAs: now) {
            parts.append(Fmt.relativeDay(day, now: now, calendar: calendar))
        }
        if let deadline = task.deadline {
            parts.append("échéance \(Fmt.relativeDay(deadline, now: now, calendar: calendar))")
        }
        if task.recurrence != .none { parts.append(task.recurrence.label.lowercased()) }
        return parts.joined(separator: " · ")
    }
}
