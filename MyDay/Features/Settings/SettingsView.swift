import SwiftUI
import UniformTypeIdentifiers

/// Réglages : prénom, journée type, travail, calendrier Outlook (lien ICS), verrouillage.
struct SettingsView: View {
    /// Dans le panneau latéral : bouton de fermeture au lieu de « OK ».
    var onClose: (() -> Void)?
    @Environment(PlannerStore.self) private var store
    @Environment(CalendarFeed.self) private var feed
    @Environment(AppLock.self) private var lock
    @Environment(\.dismiss) private var dismiss
    @State private var linkDraft = ""
    @State private var confirmRemove = false
    @State private var exportDocument: JSONExportDocument?
    @State private var showExporter = false
    @State private var exportError = false
    @State private var confirmErase = false

    var body: some View {
        @Bindable var store = store
        @Bindable var lock = lock

        NavigationStack {
            Form {
                Section("Toi") {
                    TextField("Prénom (pour la salutation)", text: $store.firstName)
                        .textContentType(.givenName)
                }

                outlookSection

                Section {
                    Toggle(isOn: Binding(get: { lock.isEnabled }, set: { on in
                        Task { if on { _ = await lock.enable() } else { await lock.disable() } }
                    })) {
                        Label("Verrouiller avec \(lock.biometryName ?? "le code")", systemImage: "lock")
                    }
                    if lock.isEnabled {
                        Picker("Déverrouiller avec", selection: $lock.method) {
                            ForEach(AppLock.Method.allCases) { Text(lock.methodLabel($0)).tag($0) }
                        }
                        Picker("Reverrouiller", selection: $lock.delay) {
                            ForEach(AppLock.delays) { Text($0.label).tag($0.seconds) }
                        }
                        Toggle("Masquer dans le sélecteur d'apps", isOn: $lock.hidePreview)
                    }
                    if let error = lock.lastError {
                        Text(error).font(.dsCaption).foregroundStyle(DS.Palette.negative)
                    }
                } header: {
                    Text("Confidentialité")
                } footer: {
                    Text(lock.method == .biometricsOnly
                         ? "Sans code de secours : si Face ID échoue plusieurs fois, iOS demandera le code de l'iPhone pour réactiver Face ID."
                         : "MyDay demande Face ID à l'ouverture et quand tu y reviens après le délai choisi. Le code de l'iPhone sert de secours.")
                }

                Section {
                    timePicker("Début", minutes: $store.preferences.dayStart)
                    timePicker("Fin", minutes: $store.preferences.dayEnd)
                } header: {
                    Text("Ma journée")
                } footer: {
                    Text("Le solde se calcule entre ces deux heures. MyDay ne place rien avant le début ni après la fin.")
                }

                Section {
                    timePicker("Début du travail", minutes: $store.preferences.workStart)
                    timePicker("Fin du travail", minutes: $store.preferences.workEnd)
                    ForEach(weekdayOrder, id: \.self) { weekday in
                        Toggle(weekdayName(weekday), isOn: Binding(
                            get: { store.preferences.workdays.contains(weekday) },
                            set: { on in
                                if on { store.preferences.workdays.insert(weekday) }
                                else { store.preferences.workdays.remove(weekday) }
                            }))
                    }
                } header: {
                    Text("Travail")
                } footer: {
                    Text("Sert à comprendre « après le travail » et à répéter les tâches les jours travaillés.")
                }

                Section {
                    Button {
                        do {
                            exportDocument = JSONExportDocument(data: try store.makeExport().encoded())
                            showExporter = true
                        } catch {
                            exportError = true
                        }
                    } label: {
                        Label("Exporter mes données", systemImage: "square.and.arrow.up")
                    }
                    Button(role: .destructive) {
                        confirmErase = true
                    } label: {
                        Label("Tout effacer", systemImage: "trash")
                    }
                } header: {
                    Text("Mes données")
                } footer: {
                    Text("L'export crée un fichier lisible (JSON) avec tes tâches, rendez-vous, clients et réglages. « Tout effacer » supprime définitivement toutes les données de MyDay sur cet iPhone, y compris le lien Outlook.")
                }

                Section {
                    LabeledContent("Données", value: "Sur cet iPhone")
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")
                } footer: {
                    Text("MyDay n'a ni compte, ni serveur, ni publicité, ni statistiques d'usage. Tes tâches, clients et réglages restent sur cet iPhone. La seule connexion est le téléchargement de ton calendrier Outlook, en HTTPS. Les propositions viennent de règles simples (priorités, échéances, temps libre), pas d'une IA.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(DS.Palette.sheet)
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    if let onClose {
                        Button { onClose() } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("Fermer les réglages")
                    } else {
                        Button("OK") { dismiss() }
                    }
                }
            }
            .fileExporter(isPresented: $showExporter, document: exportDocument, contentType: .json,
                          defaultFilename: "MyDay-export-\(exportDate)") { _ in
                exportDocument = nil
            }
            .alert("Export impossible", isPresented: $exportError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Le fichier n'a pas pu être préparé. Réessaie.")
            }
            .confirmationDialog("Effacer toutes tes données ?", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Tout effacer définitivement", role: .destructive) {
                    feed.remove(store: store)
                    store.eraseAllData()
                    SharedStore.clearAll()
                    linkDraft = ""
                }
            } message: {
                Text("Tâches, rendez-vous, clients, priorités, prénom, journée type et lien Outlook seront supprimés de cet iPhone. C'est irréversible : exporte d'abord tes données si tu veux les garder.")
            }
            .confirmationDialog("Retirer le calendrier Outlook ?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Retirer", role: .destructive) {
                    feed.remove(store: store)
                    linkDraft = ""
                }
            } message: {
                Text("Les rendez-vous importés disparaissent de MyDay. Rien n'est modifié dans Outlook.")
            }
        }
        .presentationBackground(DS.Palette.sheet)
        .onAppear { linkDraft = feed.link }
    }

    // MARK: - Outlook

    @ViewBuilder
    private var outlookSection: some View {
        Section {
            TextField("https://outlook.office365.com/…/calendar.ics", text: $linkDraft, axis: .vertical)
                .font(.dsCallout)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .lineLimit(1...3)
            if linkDraft.trimmingCharacters(in: .whitespacesAndNewlines) != feed.link {
                Button("Enregistrer et importer") {
                    feed.link = linkDraft
                    Task { await feed.sync(store: store) }
                }
                .disabled(linkDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if feed.isConfigured {
                HStack {
                    Text("État")
                    Spacer()
                    if feed.isSyncing {
                        ProgressView()
                    } else if feed.lastError != nil {
                        Label("Erreur", systemImage: "exclamationmark.triangle").foregroundStyle(DS.Palette.negative)
                    } else if let last = feed.lastSync {
                        Label("\(feed.eventCount) rendez-vous · \(Fmt.time(last))", systemImage: "circle.fill")
                            .labelStyle(StatusLabelStyle())
                            .foregroundStyle(DS.Palette.positive)
                    }
                }
                Button("Actualiser maintenant") { Task { await feed.sync(store: store) } }
                    .disabled(feed.isSyncing)
                Button("Retirer le lien", role: .destructive) { confirmRemove = true }
            }
            if let error = feed.lastError {
                Text(error).font(.dsCaption).foregroundStyle(DS.Palette.negative)
            }
        } header: {
            Text("Calendrier Outlook")
        } footer: {
            Text("Dans Outlook sur le web : Paramètres › Calendrier › Calendriers partagés › Publier un calendrier, puis copie le lien « ICS ». Les rendez-vous Outlook sont fixes : MyDay ne les modifie jamais. Le lien reste sur cet iPhone.")
        }
    }

    // MARK: - Outils

    private var exportDate: String {
        let c = store.calendar.dateComponents([.year, .month, .day], from: store.now)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]

    private func weekdayName(_ weekday: Int) -> String {
        let names = ["Dimanche", "Lundi", "Mardi", "Mercredi", "Jeudi", "Vendredi", "Samedi"]
        return names[(weekday - 1 + 7) % 7]
    }

    private func timePicker(_ title: String, minutes: Binding<Int>) -> some View {
        let cal = store.calendar
        let base = cal.startOfDay(for: store.now)
        return DatePicker(title, selection: Binding(
            get: { base.addingTimeInterval(TimeInterval(minutes.wrappedValue * 60)) },
            set: { date in
                let parts = cal.dateComponents([.hour, .minute], from: date)
                minutes.wrappedValue = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }), displayedComponents: .hourAndMinute)
    }
}

/// Petit point de couleur + texte.
private struct StatusLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 7))
            configuration.title
        }
    }
}
