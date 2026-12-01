import SwiftUI

/// Création ou modification d'une tâche.
struct TaskEditorView: View {
    let task: PlanTask?
    let defaultDay: Date?
    var defaultClient: UUID?

    @Environment(PlannerStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var notes = ""
    @State private var duration = 30
    @State private var priority: TaskPriority = .normal
    @State private var category: TaskCategory = .personal
    @State private var window: DayWindow = .anytime
    @State private var recurrence: Recurrence = .none
    @State private var hasDay = true
    @State private var day = Date()
    @State private var isFixed = false
    @State private var fixedTime = Date()
    @State private var hasDeadline = false
    @State private var deadline = Date()
    @State private var dependsOn: UUID?
    @State private var clientID: UUID?
    @State private var isFocus = false
    @State private var confirmDelete = false
    @State private var loaded = false

    static let durations = [5, 10, 15, 20, 30, 45, 60, 90, 120, 180, 240]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Que faut-il faire ?", text: $title, axis: .vertical)
                        .font(.system(.title3, weight: .medium))
                    Picker("Durée estimée", selection: $duration) {
                        ForEach(durationOptions, id: \.self) { Text(Fmt.duration($0)).tag($0) }
                    }
                    Picker("Priorité", selection: $priority) {
                        ForEach(TaskPriority.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    Picker("Client", selection: $clientID) {
                        Text("Aucun").tag(UUID?.none)
                        ForEach(store.clients) { client in
                            Text(client.name).tag(UUID?.some(client.id))
                        }
                    }
                    Toggle("Priorité du jour", isOn: $isFocus)
                        .disabled(!isFocus && store.focusTasks(on: store.today).filter { $0.id != task?.id }.count >= 3)
                    Picker("Catégorie", selection: $category) {
                        ForEach(TaskCategory.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                }

                Section("Quand") {
                    Toggle("Prévoir un jour", isOn: $hasDay.animation())
                    if hasDay {
                        DatePicker("Jour", selection: $day, displayedComponents: .date)
                        Toggle("Heure fixe", isOn: $isFixed.animation())
                        if isFixed {
                            DatePicker("Heure", selection: $fixedTime, displayedComponents: .hourAndMinute)
                        } else {
                            Picker("Moment", selection: $window) {
                                ForEach(DayWindow.allCases, id: \.self) { Text($0.label).tag($0) }
                            }
                        }
                    }
                    Picker("Répéter", selection: $recurrence) {
                        ForEach(Recurrence.allCases) { Text($0.label).tag($0) }
                    }
                }

                Section {
                    Toggle("Échéance", isOn: $hasDeadline.animation())
                    if hasDeadline {
                        DatePicker("À finir avant le", selection: $deadline, displayedComponents: .date)
                    }
                    if !otherTasks.isEmpty {
                        Picker("Après la tâche", selection: $dependsOn) {
                            Text("Aucune").tag(UUID?.none)
                            ForEach(otherTasks) { Text($0.title).tag(UUID?.some($0.id)) }
                        }
                    }
                } footer: {
                    Text("Une heure fixe n'est jamais déplacée. Sinon, MyDay place la tâche dans un créneau libre et te demande avant de la déplacer.")
                }

                Section("Notes") {
                    TextField("Détails, liens…", text: $notes, axis: .vertical)
                        .lineLimit(3...8)
                }

                if task != nil {
                    Section {
                        Button("Supprimer la tâche", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(DS.Palette.sheet)
            .navigationTitle(task == nil ? "Nouvelle tâche" : "Modifier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer", action: save)
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .confirmationDialog("Supprimer cette tâche ?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Supprimer", role: .destructive) {
                    if let task { store.delete(task) }
                    dismiss()
                }
            }
        }
        .onAppear(perform: load)
        .presentationBackground(DS.Palette.sheet)
    }

    private var durationOptions: [Int] {
        Self.durations.contains(duration) ? Self.durations : (Self.durations + [duration]).sorted()
    }

    private var otherTasks: [PlanTask] {
        store.tasks.filter { !$0.isDone && $0.id != task?.id }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        let cal = store.calendar
        guard let task else {
            clientID = defaultClient
            day = defaultDay ?? store.today
            fixedTime = cal.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
            deadline = day
            return
        }
        title = task.title
        notes = task.notes
        duration = task.durationMinutes
        priority = task.priority
        category = task.category
        window = task.window
        recurrence = task.recurrence
        hasDay = task.day != nil
        day = task.day ?? store.today
        isFixed = task.isFixed
        fixedTime = task.plannedStart ?? cal.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
        hasDeadline = task.deadline != nil
        deadline = task.deadline ?? day
        dependsOn = task.dependsOnIDs.first
        clientID = task.clientID
        isFocus = store.isFocus(task)
    }

    private func save() {
        let cal = store.calendar
        let target = task ?? PlanTask(title: "")
        let oldDay = target.day.map { cal.startOfDay(for: $0) }
        let wasFixed = target.isFixed
        let oldStart = target.plannedStart

        target.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        target.notes = notes
        target.durationMinutes = duration
        target.priority = priority
        target.category = category
        target.window = isFixed ? .anytime : window
        target.recurrence = recurrence
        target.day = hasDay ? cal.startOfDay(for: day) : nil
        target.isFixed = hasDay && isFixed
        // Échéance : fin de la journée choisie.
        target.deadline = hasDeadline
            ? cal.date(bySettingHour: 23, minute: 59, second: 0, of: deadline) : nil
        target.dependsOnIDs = dependsOn.map { [$0] } ?? []
        target.clientID = clientID

        if target.isFixed, let day = target.day {
            let time = cal.dateComponents([.hour, .minute], from: fixedTime)
            target.plannedStart = cal.date(bySettingHour: time.hour ?? 9, minute: time.minute ?? 0, second: 0, of: day)
        } else if wasFixed {
            target.plannedStart = nil
        }

        let wasFocus = store.isFocus(target)
        if task == nil {
            store.add(target)
        } else {
            let dayChanged = oldDay != target.day.map { cal.startOfDay(for: $0) }
            store.update(target, dayChanged: dayChanged || (wasFixed && !target.isFixed && oldStart != nil))
        }
        if isFocus && !wasFocus { store.addToFocus(target) }
        if !isFocus && wasFocus { store.removeFromFocus(target) }
        dismiss()
    }
}
