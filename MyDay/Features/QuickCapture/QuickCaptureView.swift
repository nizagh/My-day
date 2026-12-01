import SwiftUI

/// Saisie rapide : une phrase en français, interprétée et corrigeable avant l'ajout.
/// La dictée se fait avec le micro du clavier de l'iPhone.
struct QuickCaptureView: View {
    let defaultDay: Date?
    var defaultClient: UUID?

    @Environment(PlannerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    @State private var text = ""
    // Corrections faites à la main (prioritaires sur ce qui a été compris).
    @State private var dayOverride: Date??
    @State private var windowOverride: DayWindow?
    @State private var durationOverride: Int?
    @State private var priorityOverride: TaskPriority?
    @State private var timeOverride: Int??
    @State private var clientOverride: UUID??
    @State private var added = 0

    private var parsed: ParsedCapture {
        CaptureParser.parse(text, now: store.now, calendar: store.calendar)
    }

    private var day: Date? {
        if let dayOverride { return dayOverride }
        return parsed.day ?? defaultDay.map { store.calendar.startOfDay(for: $0) } ?? store.today
    }
    private var window: DayWindow { windowOverride ?? parsed.window ?? .anytime }
    private var duration: Int { durationOverride ?? parsed.duration ?? 30 }
    private var priority: TaskPriority { priorityOverride ?? parsed.priority ?? .normal }
    /// Client : choisi à la main, sinon reconnu dans la phrase (« … Dupont … »), sinon celui de la fiche ouverte.
    private var client: PlanClient? {
        if let clientOverride { return store.client(id: clientOverride) }
        return store.clientMatching(text) ?? store.client(id: defaultClient)
    }

    private var time: Int? {
        if let timeOverride { return timeOverride }
        return parsed.time
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.l) {
            HStack {
                Text("Nouvelle tâche").font(.dsTitle)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(.footnote, weight: .bold))
                        .foregroundStyle(DS.Palette.text)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(DS.Palette.fill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Fermer")
            }

            TextField("Ex. : acheter du lait demain après le travail", text: $text)
                .font(.system(.title3))
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(add)
                .padding(DS.Space.l)
                .background(RoundedRectangle(cornerRadius: DS.Radius.control, style: .continuous).fill(DS.Palette.fill))
                .overlay(RoundedRectangle(cornerRadius: DS.Radius.control, style: .continuous)
                    .strokeBorder(DS.Palette.hairline, lineWidth: 1))

            if !parsed.title.isEmpty {
                VStack(alignment: .leading, spacing: DS.Space.s + 2) {
                    Text("J'ai compris · touche pour corriger")
                        .font(.system(.footnote, weight: .semibold))
                        .foregroundStyle(DS.Palette.textSecondary)
                    HStack(spacing: DS.Space.m) {
                        CapsuleIcon(symbol: client == nil ? TaskCategory.personal.symbol : TaskCategory.work.symbol,
                                    tint: store.color(of: client) ?? TaskCategory.personal.tint, width: 42, height: 42)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(summary).font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
                            Text(parsed.title).font(.system(.body, weight: .medium))
                        }
                    }
                    chips
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            Spacer(minLength: 0)

            Button(action: add) {
                Text(buttonTitle)
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(parsed.title.isEmpty)
            .opacity(parsed.title.isEmpty ? 0.5 : 1)
            .sensoryFeedback(.success, trigger: added)
        }
        .padding(DS.Space.xl)
        .animation(DS.Motion.spring, value: parsed.title.isEmpty)
        .presentationDetents([.medium, .large])
        .presentationBackground(DS.Palette.sheet)
        .presentationCornerRadius(32)
        .onAppear { focused = true }
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: DS.Space.s) {
                if !store.clients.isEmpty {
                    Menu {
                        Button("Aucun") { clientOverride = .some(nil) }
                        ForEach(store.clients) { item in
                            Button(item.name) { clientOverride = .some(item.id) }
                        }
                    } label: {
                        ValueChip(label: "Client", value: client?.name ?? "aucun")
                    }
                }

                Menu {
                    ForEach(0..<8, id: \.self) { offset in
                        let date = store.calendar.date(byAdding: .day, value: offset, to: store.today) ?? store.today
                        Button(Fmt.capitalized(Fmt.relativeDay(date, now: store.now, calendar: store.calendar))) {
                            dayOverride = .some(date)
                        }
                    }
                    Button("Sans jour") { dayOverride = .some(nil) }
                } label: {
                    ValueChip(label: "Quand", value: day.map { Fmt.relativeDay($0, now: store.now, calendar: store.calendar) } ?? "sans jour")
                }

                Menu {
                    Button("Pas d'heure fixe") { timeOverride = .some(nil) }
                    ForEach(Array(stride(from: 7 * 60, through: 21 * 60, by: 30)), id: \.self) { minutes in
                        Button(clock(minutes)) { timeOverride = .some(minutes) }
                    }
                } label: {
                    ValueChip(label: "Heure", value: time.map { "\(clock($0)) · fixe" } ?? "libre")
                }

                if time == nil {
                    Menu {
                        ForEach(DayWindow.allCases, id: \.self) { item in
                            Button(item.label) { windowOverride = item }
                        }
                    } label: {
                        ValueChip(label: "Moment", value: window.label.lowercased())
                    }
                }

                Menu {
                    ForEach(TaskEditorView.durations, id: \.self) { minutes in
                        Button(Fmt.duration(minutes)) { durationOverride = minutes }
                    }
                } label: {
                    ValueChip(label: "Durée", value: Fmt.duration(duration))
                }

                Menu {
                    ForEach(TaskPriority.allCases, id: \.self) { item in
                        Button(item.label) { priorityOverride = item }
                    }
                } label: {
                    ValueChip(label: "Priorité", value: priority.label.lowercased())
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private var summary: String {
        var parts: [String] = []
        if let client { parts.append(client.name) }
        if let day { parts.append(Fmt.capitalized(Fmt.relativeDay(day, now: store.now, calendar: store.calendar))) }
        if let time { parts.append("à \(clock(time))") } else if window != .anytime { parts.append(window.label.lowercased()) }
        parts.append(Fmt.duration(duration))
        return parts.joined(separator: " · ")
    }

    private var buttonTitle: String {
        guard let day else { return "Ajouter" }
        return "Ajouter à \(Fmt.relativeDay(day, now: store.now, calendar: store.calendar))"
    }

    private func clock(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    private func add() {
        let title = parsed.title
        guard !title.isEmpty else { return }
        let task = PlanTask(title: title, durationMinutes: duration, day: day)
        task.priority = priority
        if let day, let time {
            task.isFixed = true
            task.plannedStart = store.calendar.date(bySettingHour: time / 60, minute: time % 60, second: 0, of: day)
        } else {
            task.window = window
        }
        task.clientID = client?.id
        if client != nil { task.category = .work }
        store.add(task)
        added += 1
        dismiss()
    }
}
