import SwiftUI

/// Fiche client : dernier contact, rendez-vous, tâches ouvertes, temps de la semaine, notes.
struct ClientDetailView: View {
    let clientID: UUID
    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        if let client = store.client(id: clientID) {
            content(client)
        } else {
            ContentUnavailableView("Client retiré", systemImage: "person.crop.circle.badge.xmark")
        }
    }

    private func content(_ client: PlanClient) -> some View {
        let color = DS.Palette.client(client.colorIndex)
        let input = store.attentionInput(for: client)
        let followUp = ClientAttention.needsFollowUp(input)
        let open = store.openTasks(of: client).sorted { Scheduler.isMoreUrgent($0.engine, $1.engine) }
        let events = store.upcomingEvents(of: client).prefix(5)

        return ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.xl) {
                HStack(spacing: DS.Space.l) {
                    ClientAvatar(initials: client.initials, color: color, size: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(client.name).font(.dsDisplay).lineLimit(2).minimumScaleFactor(0.7)
                        Text(contactText(input.daysSinceContact, followUp: followUp))
                            .font(.dsCallout)
                            .foregroundStyle(followUp ? DS.Palette.negative : DS.Palette.textSecondary)
                    }
                }

                HStack(spacing: DS.Space.m) {
                    Button("J'ai eu un contact") { store.markContact(client) }
                        .buttonStyle(PrimaryButtonStyle(height: 46))
                        .sensoryFeedback(.success, trigger: client.lastContact)
                    Button("+ Tâche") { router.present(.capture(day: store.today, clientID: client.id)) }
                        .buttonStyle(PillButtonStyle(height: 46, fullWidth: true))
                }

                section("Prochains rendez-vous") {
                    if events.isEmpty {
                        Text(store.events.contains(where: \.isImported) ? "Aucun rendez-vous à venir avec ce client."
                             : "Aucun rendez-vous. Ajoute ton calendrier Outlook dans Réglages : les rendez-vous dont le titre contient le nom du client s'affichent ici.")
                            .font(.dsCallout).foregroundStyle(DS.Palette.textSecondary)
                    } else {
                        ForEach(Array(events)) { event in
                            Button { router.present(.editEvent(event.id)) } label: {
                                HStack(spacing: DS.Space.m) {
                                    RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 5, height: 36)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(event.title).font(.system(.body, weight: .medium)).foregroundStyle(DS.Palette.text)
                                        Text(eventMeta(event)).font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, DS.Space.xs)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                section("Tâches ouvertes · \(open.count)") {
                    if open.isEmpty {
                        Text("Aucune tâche en cours pour ce client.").font(.dsCallout).foregroundStyle(DS.Palette.textSecondary)
                    }
                    ForEach(open) { task in
                        HStack(spacing: DS.Space.m) {
                            Button { router.present(.editTask(task.id)) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        if store.isFocus(task), let rank = task.focusRank {
                                            Text("P\(rank)").font(.system(.caption, weight: .bold)).foregroundStyle(color)
                                        }
                                        Text(task.title).font(.dsBody).foregroundStyle(DS.Palette.text)
                                    }
                                    Text(taskMeta(task)).font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            CheckBox(isOn: task.isDone, tint: color, label: "Marquer « \(task.title) » comme faite") {
                                store.toggleDone(task)
                            }
                        }
                    }
                }

                weekSection(client, color: color)

                if !client.notes.isEmpty {
                    section("Notes") {
                        Text(client.notes).font(.dsCallout).foregroundStyle(DS.Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, DS.Space.screen)
            .padding(.top, DS.Space.s)
            .padding(.bottom, 60)
        }
        .scrollIndicators(.hidden)
        .background(ScreenBackground(glow: color))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    store.toggleFavorite(client)
                } label: {
                    Image(systemName: client.isFavorite ? "star.fill" : "star")
                }
                .accessibilityLabel(client.isFavorite ? "Retirer des favoris" : "Ajouter aux favoris")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Modifier") { router.present(.editClient(client.id)) }
            }
        }
    }

    @ViewBuilder
    private func weekSection(_ client: PlanClient, color: Color) -> some View {
        let cal = store.calendar
        let start = cal.dateInterval(of: .weekOfYear, for: store.now)?.start ?? store.today
        let end = cal.date(byAdding: .day, value: 7, to: start) ?? store.today
        let totals = TimeReport.totals(store.timeEntries(from: start, to: end))[client.id]
        if let totals, totals.planned > 0 || totals.actual > 0 {
            section("Cette semaine") {
                HStack(alignment: .firstTextBaseline) {
                    Text(Fmt.duration(totals.actual)).font(.dsNumber)
                    Text("passées sur \(Fmt.duration(totals.planned)) prévues")
                        .font(.dsCallout).foregroundStyle(DS.Palette.textSecondary)
                }
                if totals.overrun > 0 {
                    Text("\(Fmt.duration(totals.overrun)) de plus que prévu").font(.dsCaption).foregroundStyle(DS.Palette.negative)
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text(title).font(.system(.footnote, weight: .semibold)).foregroundStyle(DS.Palette.textSecondary)
            VStack(alignment: .leading, spacing: DS.Space.s) { content() }
                .dsCard()
        }
    }

    private func contactText(_ days: Int?, followUp: Bool) -> String {
        guard let days else { return "Aucun contact noté" }
        let base = days == 0 ? "Contact aujourd'hui" : (days == 1 ? "Dernier contact hier" : "Dernier contact il y a \(days) jours")
        return followUp ? base + " · à relancer" : base
    }

    private func eventMeta(_ event: PlanEvent) -> String {
        var parts = [Fmt.capitalized(Fmt.relativeDay(event.start, now: store.now, calendar: store.calendar)),
                     "\(Fmt.time(event.start)) – \(Fmt.time(event.end))"]
        if event.isImported { parts.append("Outlook") }
        return parts.joined(separator: " · ")
    }

    private func taskMeta(_ task: PlanTask) -> String {
        var parts: [String] = []
        if let day = task.day { parts.append(Fmt.relativeDay(day, now: store.now, calendar: store.calendar)) } else { parts.append("sans jour") }
        parts.append(Fmt.duration(task.durationMinutes))
        if let deadline = task.deadline { parts.append("échéance \(Fmt.relativeDay(deadline, now: store.now, calendar: store.calendar))") }
        return parts.joined(separator: " · ")
    }
}

/// Création ou modification d'un client.
struct ClientEditorView: View {
    let client: PlanClient?
    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var notes = ""
    @State private var colorIndex = 0
    @State private var followUpDays = 10
    @State private var isFavorite = false
    @State private var confirmDelete = false
    @State private var loaded = false

    private let followUpOptions = [3, 5, 7, 10, 14, 21, 30, 60]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nom du client (entreprise)", text: $name)
                        .font(.system(.title3, weight: .medium))
                        .textInputAutocapitalization(.words)
                    Toggle("Favori", isOn: $isFavorite)
                } footer: {
                    Text("Les rendez-vous Outlook dont le titre contient ce nom sont rattachés automatiquement.")
                }

                Section("Couleur") {
                    HStack(spacing: DS.Space.s) {
                        ForEach(DS.Palette.clients.indices, id: \.self) { index in
                            Button {
                                colorIndex = index
                            } label: {
                                Circle().fill(DS.Palette.client(index))
                                    .frame(width: 30, height: 30)
                                    .overlay(Circle().strokeBorder(DS.Palette.text, lineWidth: colorIndex == index ? 2 : 0).padding(-4))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Couleur \(index + 1)")
                            .accessibilityAddTraits(colorIndex == index ? [.isSelected] : [])
                        }
                    }
                }

                Section {
                    Picker("Relancer après", selection: $followUpDays) {
                        ForEach(followUpOptions, id: \.self) { Text("\($0) jours").tag($0) }
                    }
                } footer: {
                    Text("Sans contact noté depuis ce délai, le client passe « à relancer » et se rapproche du centre du radar.")
                }

                Section("Notes") {
                    TextField("Contrat, habitudes, interlocuteurs…", text: $notes, axis: .vertical)
                        .lineLimit(3...10)
                }

                if client != nil {
                    Section {
                        Button("Retirer ce client", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text("Ses tâches restent, sans client.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(DS.Palette.sheet)
            .navigationTitle(client == nil ? "Nouveau client" : "Modifier le client")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer", action: save)
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .confirmationDialog("Retirer ce client ?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Retirer", role: .destructive) {
                    if let client {
                        router.clientPath.removeAll { $0 == client.id }
                        store.deleteClient(client)
                    }
                    dismiss()
                }
            }
        }
        .presentationBackground(DS.Palette.sheet)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let client {
                name = client.name
                notes = client.notes
                colorIndex = client.colorIndex
                followUpDays = client.followUpDays
                isFavorite = client.isFavorite
                if !followUpOptions.contains(followUpDays) { followUpDays = 10 }
            } else {
                colorIndex = store.nextClientColor
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let client {
            client.name = trimmed
            client.notes = notes
            client.colorIndex = colorIndex
            client.followUpDays = followUpDays
            client.isFavorite = isFavorite
            store.updateClient(client)
        } else {
            let new = PlanClient(name: trimmed, colorIndex: colorIndex)
            new.notes = notes
            new.followUpDays = followUpDays
            new.isFavorite = isFavorite
            new.lastContact = store.now
            store.addClient(new)
        }
        dismiss()
    }
}
