import SwiftUI

/// Création ou modification d'un rendez-vous (fixe : il n'est jamais déplacé par MyDay).
struct EventEditorView: View {
    let event: PlanEvent?
    let defaultDay: Date

    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var start = Date()
    @State private var duration = 60
    @State private var travel = 0
    @State private var category: TaskCategory = .meeting
    @State private var notes = ""
    @State private var clientID: UUID?
    @State private var confirmDelete = false
    @State private var loaded = false

    private let travelOptions = [0, 5, 10, 15, 20, 30, 45, 60, 90]
    private static let durations = [15, 30, 45, 60, 90, 120, 180, 240, 360, 480]

    private var durationOptions: [Int] {
        Self.durations.contains(duration) ? Self.durations : (Self.durations + [duration]).sorted()
    }

    private var isImported: Bool { event?.isImported ?? false }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Rendez-vous", text: $title)
                        .font(.system(.title3, weight: .medium))
                    DatePicker("Début", selection: $start)
                    Picker("Durée", selection: $duration) {
                        ForEach(durationOptions, id: \.self) { Text(Fmt.duration($0)).tag($0) }
                    }
                    LabeledContent("Fin", value: Fmt.time(start.addingTimeInterval(TimeInterval(duration * 60))))
                    Picker("Trajet avant", selection: $travel) {
                        ForEach(travelOptions, id: \.self) { Text($0 == 0 ? "Aucun" : Fmt.duration($0)).tag($0) }
                    }
                    Picker("Catégorie", selection: $category) {
                        ForEach(TaskCategory.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                    if isImported {
                        LabeledContent("Client", value: event.flatMap { store.client(for: $0)?.name } ?? "Aucun")
                    } else {
                        Picker("Client", selection: $clientID) {
                            Text("Aucun").tag(UUID?.none)
                            ForEach(store.clients) { client in Text(client.name).tag(UUID?.some(client.id)) }
                        }
                    }
                } footer: {
                    Text(isImported
                         ? "Rendez-vous de ton calendrier Outlook : il se modifie dans Outlook. Il est rattaché au client dont le nom apparaît dans son titre."
                         : "Un rendez-vous ne bouge jamais. Le trajet est réservé avant, et les tâches s'organisent autour.")
                }
                .disabled(isImported)

                if let event {
                    Section {
                        HStack(spacing: DS.Space.s) {
                            ForEach([15, 30, 60], id: \.self) { minutes in
                                Button("+ \(Fmt.duration(minutes))") { extend(event, by: minutes) }
                                    .buttonStyle(PillButtonStyle(fullWidth: true))
                            }
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    } header: {
                        Text("Il dure plus longtemps ?")
                    } footer: {
                        Text("MyDay te proposera une journée qui tient, sans rien déplacer sans ton accord.")
                    }
                }

                if !isImported {
                    Section("Notes") {
                        TextField("Adresse, détails…", text: $notes, axis: .vertical)
                            .lineLimit(2...6)
                    }
                }

                if event != nil && !isImported {
                    Section {
                        Button("Supprimer le rendez-vous", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(DS.Palette.sheet)
            .navigationTitle(event == nil ? "Nouveau rendez-vous" : "Rendez-vous")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isImported {
                        Button("OK") { dismiss() }
                    } else {
                        Button("Enregistrer", action: save)
                            .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .confirmationDialog("Supprimer ce rendez-vous ?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Supprimer", role: .destructive) {
                    if let event { store.delete(event) }
                    dismiss()
                }
            }
        }
        .onAppear(perform: load)
        .presentationBackground(DS.Palette.sheet)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let event {
            title = event.title
            start = event.start
            duration = max(5, Int(event.end.timeIntervalSince(event.start) / 60))
            travel = event.travelMinutes
            category = event.category
            clientID = event.clientID
            notes = event.notes
        } else {
            let cal = store.calendar
            let base: Date
            if cal.isDate(defaultDay, inSameDayAs: store.now) {
                base = Scheduler.roundUp(store.now.addingTimeInterval(1800), minutes: 30)
            } else {
                base = cal.date(bySettingHour: 10, minute: 0, second: 0, of: defaultDay) ?? defaultDay
            }
            start = base
            duration = 60
        }
    }

    private func save() {
        let end = start.addingTimeInterval(TimeInterval(duration * 60))
        let target = event ?? PlanEvent(title: "", start: start, end: end)
        target.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        target.start = start
        target.end = end
        target.travelMinutes = travel
        target.category = category
        target.notes = notes
        target.clientID = clientID
        if event == nil { store.add(target) } else { store.update(target) }
        dismiss()
        showProposalIfNeeded(for: start)
    }

    private func extend(_ event: PlanEvent, by minutes: Int) {
        store.extend(event, minutes: minutes)
        dismiss()
        showProposalIfNeeded(for: event.start)
    }

    /// Si le changement bouscule la journée, ouvrir la proposition de nouvelle journée.
    private func showProposalIfNeeded(for day: Date) {
        let dayStart = store.calendar.startOfDay(for: day)
        if !store.proposal(for: dayStart).significantChanges.isEmpty {
            router.present(.adjust(day: dayStart, reorder: false))
        } else {
            store.placeNewTasks(on: dayStart)
        }
    }
}
