import SwiftUI

/// Réglages : prénom, journée type, heures de travail, jours travaillés.
struct SettingsView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var store = store

        NavigationStack {
            Form {
                Section("Toi") {
                    TextField("Prénom (pour la salutation)", text: $store.firstName)
                        .textContentType(.givenName)
                }

                Section {
                    timePicker("Début", minutes: $store.preferences.dayStart)
                    timePicker("Fin", minutes: $store.preferences.dayEnd)
                } header: {
                    Text("Ma journée")
                } footer: {
                    Text("MyDay ne place rien avant le début ni après la fin.")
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
                    LabeledContent("Données", value: "Sur cet iPhone")
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")
                } footer: {
                    Text("Les propositions de MyDay viennent de règles simples (échéances, priorités, temps libre), pas d'une IA.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(DS.Palette.sheet)
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
        .presentationBackground(DS.Palette.sheet)
    }

    /// Lundi → dimanche (numéros de `Calendar` : 2 … 7 puis 1).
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
