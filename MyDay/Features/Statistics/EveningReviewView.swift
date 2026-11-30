import SwiftUI

/// Bilan du soir : ce qui est fait, ce qui reste (à replacer en un geste), et un aperçu de demain.
struct EveningReviewView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var pickingDayFor: PlanTask?
    @State private var pickedDay = Date()
    @State private var dropping: PlanTask?

    var body: some View {
        let today = store.today
        let tomorrow = store.calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let todays = store.tasks(on: today)
        let done = todays.filter(\.isDone)
        let remaining = (todays + store.overdueTasks).filter { !$0.isDone }
        let spent = done.reduce(0) { $0 + $1.durationMinutes }

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xl) {
                    VStack(alignment: .leading, spacing: DS.Space.xs) {
                        Text(Fmt.capitalized(Fmt.longDay(today))).font(.dsCaption).foregroundStyle(DS.Palette.textSecondary)
                        Text(headline(done: done.count, remaining: remaining.count)).font(.dsDisplay)
                    }

                    HStack(alignment: .top, spacing: DS.Space.xxl) {
                        Stat(value: "\(done.count)", label: done.count > 1 ? "faites" : "faite")
                        Stat(value: "\(remaining.count)", label: remaining.count > 1 ? "restantes" : "restante")
                        Stat(value: Fmt.duration(spent), label: "sur tes tâches (estimé)")
                    }

                    if !remaining.isEmpty {
                        VStack(alignment: .leading, spacing: DS.Space.s + 2) {
                            SectionLabel(text: "Pas terminées · où les placer ?")
                            ForEach(remaining) { task in
                                RemainingCard(task: task, suggestion: suggestion(for: task, on: tomorrow),
                                              now: store.now, calendar: store.calendar,
                                              onSuggestion: { start in store.move(task, to: tomorrow, at: start) },
                                              onTomorrow: { store.move(task, to: tomorrow) },
                                              onOtherDay: { pickedDay = tomorrow; pickingDayFor = task },
                                              onDrop: { dropping = task })
                            }
                        }
                    }

                    TomorrowCard(text: tomorrowSummary(tomorrow))
                }
                .padding(DS.Space.xl)
                .padding(.bottom, 100)
            }
            .scrollIndicators(.hidden)
            .background(ScreenBackground(glow: DS.Palette.lilac, secondGlow: DS.Palette.amber))
            .safeAreaInset(edge: .bottom) {
                Button("Valider et préparer demain") {
                    for task in remaining where store.calendar.startOfDay(for: task.day ?? today) <= today {
                        store.move(task, to: tomorrow)
                    }
                    store.placeNewTasks(on: tomorrow)
                    dismiss()
                }
                .buttonStyle(GoldButtonStyle(height: 54))
                .padding(.horizontal, DS.Space.xl)
                .padding(.vertical, DS.Space.m)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .sheet(item: $pickingDayFor) { task in
                NavigationStack {
                    DatePicker("Jour", selection: $pickedDay, in: tomorrow..., displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .padding()
                        .navigationTitle("Reporter « \(task.title) »")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("Annuler") { pickingDayFor = nil } }
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Reporter") {
                                    store.move(task, to: pickedDay)
                                    pickingDayFor = nil
                                }
                            }
                        }
                }
                .presentationDetents([.medium, .large])
            }
            .confirmationDialog("Abandonner « \(dropping?.title ?? "") » ?", isPresented: Binding(
                get: { dropping != nil }, set: { if !$0 { dropping = nil } }), titleVisibility: .visible) {
                Button("Abandonner", role: .destructive) {
                    if let dropping { store.drop(dropping) }
                    dropping = nil
                }
            } message: {
                Text("Elle disparaît de tes listes.")
            }
        }
        .presentationBackground(DS.Palette.background)
    }

    private func headline(done: Int, remaining: Int) -> String {
        let name = store.firstName.isEmpty ? "" : ", \(store.firstName)"
        if done == 0 && remaining == 0 { return "Journée calme\(name)." }
        if remaining == 0 { return "Tout est fait\(name)." }
        if done >= remaining { return "Belle journée\(name)." }
        return "Demain sera plus simple\(name)."
    }

    /// Premier créneau libre demain pour cette tâche (moteur de planification).
    private func suggestion(for task: PlanTask, on tomorrow: Date) -> Date? {
        var request = store.request(for: tomorrow)
        var engine = task.engine
        engine.plannedStart = nil
        engine.isFixed = false
        engine.startedAt = nil
        request.tasks.removeAll { $0.id == task.id }
        request.tasks.append(engine)
        return Scheduler.plan(request).plannedStarts[task.id]
    }

    private func tomorrowSummary(_ tomorrow: Date) -> String {
        let events = store.events(on: tomorrow)
        let tasks = store.tasks(on: tomorrow).filter { !$0.isDone }
        let schedule = store.schedule(for: tomorrow)
        var parts: [String] = []
        parts.append(events.isEmpty ? "Aucun rendez-vous" : (events.count == 1 ? "1 rendez-vous" : "\(events.count) rendez-vous"))
        parts.append(tasks.isEmpty ? "aucune tâche" : (tasks.count == 1 ? "1 tâche" : "\(tasks.count) tâches"))
        parts.append("environ \(Fmt.duration(schedule.freeMinutes)) libres")
        var text = parts.joined(separator: ", ") + "."
        if let first = schedule.blocks.first {
            text += " Tu commences par « \(first.title) » à \(Fmt.time(first.start))."
        }
        return text
    }
}

private struct Stat: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.dsNumber).monospacedDigit()
            Text(label).font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct RemainingCard: View {
    let task: PlanTask
    let suggestion: Date?
    let now: Date
    let calendar: Calendar
    let onSuggestion: (Date) -> Void
    let onTomorrow: () -> Void
    let onOtherDay: () -> Void
    let onDrop: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            HStack(spacing: DS.Space.m) {
                CapsuleIcon(symbol: task.category.symbol, tint: task.category.tint, width: 40, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(meta).font(.dsMicro).foregroundStyle(hasDeadlineSoon ? DS.Palette.warning : DS.Palette.textSecondary)
                    Text(task.title).font(.system(.body, weight: .medium))
                }
            }
            HStack(spacing: DS.Space.s) {
                if let suggestion {
                    Button("Demain \(Fmt.time(suggestion))") { onSuggestion(suggestion) }
                        .buttonStyle(PillButtonStyle(prominent: true, fullWidth: true))
                } else {
                    Button("Demain") { onTomorrow() }
                        .buttonStyle(PillButtonStyle(prominent: true, fullWidth: true))
                }
                Button("Autre jour", action: onOtherDay)
                    .buttonStyle(PillButtonStyle(fullWidth: true))
                Button(action: onDrop) {
                    Image(systemName: "trash")
                }
                .buttonStyle(PillButtonStyle())
                .accessibilityLabel("Abandonner")
            }
        }
        .dsCard()
    }

    private var hasDeadlineSoon: Bool {
        guard let deadline = task.deadline else { return false }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: deadline)).day ?? 99
        return days <= 1
    }

    private var meta: String {
        var parts: [String] = []
        if let deadline = task.deadline {
            parts.append("échéance \(Fmt.relativeDay(deadline, now: now, calendar: calendar))")
        } else {
            parts.append("sans échéance")
        }
        parts.append(Fmt.duration(task.durationMinutes))
        return parts.joined(separator: " · ")
    }
}

private struct TomorrowCard: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s - 2) {
            Text("Demain").font(.dsTitleSmall)
            Text(text).font(.dsCallout).foregroundStyle(DS.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .dsCard()
    }
}
