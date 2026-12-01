import SwiftUI
import UIKit

/// « Relevé » : la semaine client par client (prévu / passé, dépassements), et la journée heure par heure.
/// Tous les chiffres viennent des tâches et rendez-vous réels (temps mesuré par Commencer / Terminé quand il existe).
struct ReportView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @State private var mode = Mode.week
    @State private var weekOffset = 0
    @State private var copied = 0

    enum Mode: String, CaseIterable {
        case week = "Semaine", day = "Jour"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xl) {
                    Picker("Affichage", selection: $mode.animation(DS.Motion.spring)) {
                        ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 220)

                    if mode == .week { weekContent } else { dayContent }

                    Button {
                        router.present(.evening)
                    } label: {
                        Label("Bilan du soir", systemImage: "moon.stars")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
                .padding(.horizontal, DS.Space.screen)
                .padding(.top, DS.Space.s)
                .padding(.bottom, 140)
            }
            .scrollIndicators(.hidden)
            .background(ScreenBackground())
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: - Semaine

    private var weekRange: (start: Date, end: Date) {
        let cal = store.calendar
        let base = cal.dateInterval(of: .weekOfYear, for: store.now)?.start ?? store.today
        let start = cal.date(byAdding: .day, value: 7 * weekOffset, to: base) ?? base
        let end = cal.date(byAdding: .day, value: 7, to: start) ?? start
        return (start, end)
    }

    @ViewBuilder
    private var weekContent: some View {
        let range = weekRange
        let totals = TimeReport.totals(store.timeEntries(from: range.start, to: range.end))
        let clientRows = store.clients.compactMap { client -> ClientTotals? in
            guard let t = totals[client.id], t.planned > 0 || t.actual > 0 else { return nil }
            return ClientTotals(client: client, totals: t)
        }
        .sorted { $0.totals.actual + $0.totals.planned > $1.totals.actual + $1.totals.planned }
        let clientsActual = clientRows.reduce(0) { $0 + $1.totals.actual }
        let internalActual = totals[nil]?.actual ?? 0
        let overrun = totals.values.reduce(0) { $0 + $1.overrun }
        let lastDay = store.calendar.date(byAdding: .day, value: -1, to: range.end) ?? range.end

        HStack(alignment: .bottom) {
            ScreenTitle(title: "Relevé de la semaine",
                        subtitle: "Du \(Fmt.dayNumber(range.start)) au \(Fmt.dayNumber(lastDay)) \(Fmt.monthYear(lastDay))")
            Spacer()
            HStack(spacing: 0) {
                weekButton(-1, symbol: "chevron.left", label: "Semaine précédente")
                weekButton(1, symbol: "chevron.right", label: "Semaine suivante")
            }
        }

        HStack(spacing: DS.Space.s) {
            Tile(label: "Pour tes clients", value: Fmt.duration(clientsActual))
            Tile(label: "Interne", value: Fmt.duration(internalActual))
            Tile(label: "Dépassement", value: overrun > 0 ? "+ \(Fmt.duration(overrun))" : "0 min",
                 color: overrun > 0 ? DS.Palette.negative : nil)
        }

        if clientRows.isEmpty {
            Text(store.clients.isEmpty
                 ? "Ajoute tes clients et rattache-leur des tâches : le relevé montrera le temps passé pour chacun."
                 : "Aucun temps rattaché à un client cette semaine.")
                .font(.dsCallout)
                .foregroundStyle(DS.Palette.textSecondary)
                .dsCard()
        } else {
            VStack(alignment: .leading, spacing: DS.Space.l) {
                HStack {
                    Text("Par client · passé / prévu").font(.dsCaption).foregroundStyle(DS.Palette.textSecondary)
                    Spacer()
                    Button(copied > 0 ? "Copié" : "Copier pour facturer") {
                        UIPasteboard.general.string = billingText(rows: clientRows, range: range)
                        copied += 1
                    }
                    .font(.dsCaption)
                    .sensoryFeedback(.success, trigger: copied)
                }
                ForEach(clientRows) { row in
                    ClientTimeRow(client: row.client, totals: row.totals, reasons: overrunReasons(row.client, range: range)) {
                        router.showClient(row.client.id)
                    }
                }
            }
        }

        let neglected = store.clients.filter { client in
            totals[client.id] == nil && (store.daysSinceContact(client) ?? 0) >= 7
        }
        if weekOffset == 0, let client = neglected.first {
            NeglectedCard(client: client, days: store.daysSinceContact(client) ?? 0) {
                planCall(with: client)
            }
        }
    }

    private func weekButton(_ step: Int, symbol: String, label: String) -> some View {
        Button {
            withAnimation(DS.Motion.spring) { weekOffset += step }
        } label: {
            Image(systemName: symbol)
                .font(.system(.footnote, weight: .semibold))
                .foregroundStyle(DS.Palette.textSecondary)
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// Pourquoi un client a dépassé : rendez-vous prolongés et tâches plus longues que prévu.
    private func overrunReasons(_ client: PlanClient, range: (start: Date, end: Date)) -> [String] {
        var reasons: [String] = []
        for event in store.events where event.extendedMinutes > 0 && event.start >= range.start && event.start < range.end
            && store.client(for: event)?.id == client.id {
            reasons.append("« \(event.title) » prolongé de \(Fmt.duration(event.extendedMinutes)) \(Fmt.shortWeekday(event.start).replacingOccurrences(of: ".", with: ""))")
        }
        for task in store.tasks where task.clientID == client.id && task.isDone {
            guard let actual = task.actualMinutes, actual > task.durationMinutes, let day = task.day,
                  day >= store.calendar.startOfDay(for: range.start), day < range.end else { continue }
            reasons.append("« \(task.title) » +\(Fmt.duration(actual - task.durationMinutes))")
        }
        return reasons
    }

    private func billingText(rows: [ClientTotals], range: (start: Date, end: Date)) -> String {
        let lastDay = store.calendar.date(byAdding: .day, value: -1, to: range.end) ?? range.end
        var lines = ["Temps passé du \(Fmt.longDay(range.start)) au \(Fmt.longDay(lastDay))"]
        for row in rows {
            lines.append("\(row.client.name) : \(Fmt.duration(row.totals.actual)) (prévu \(Fmt.duration(row.totals.planned)))")
        }
        return lines.joined(separator: "\n")
    }

    /// « Prévoir 15 min » : tâche pour le prochain jour travaillé, rattachée au client.
    private func planCall(with client: PlanClient) {
        let next = Recurrence.weekdays.next(after: store.today, workdays: store.preferences.workdays,
                                            calendar: store.calendar) ?? store.today
        let task = PlanTask(title: "Point avec \(client.name)", durationMinutes: 15, day: next)
        task.clientID = client.id
        task.category = .meeting
        store.add(task)
    }

    // MARK: - Jour

    @ViewBuilder
    private var dayContent: some View {
        let day = store.today
        let schedule = store.schedule(for: day)
        let budget = store.budget(for: day)

        ScreenTitle(title: "Ma journée",
                    subtitle: "Aujourd'hui, de \(clock(store.preferences.dayStart)) à \(clock(store.preferences.dayEnd))")

        HourBars(hours: hourLoads(schedule: schedule, day: day))

        LazyVGrid(columns: [GridItem(.flexible(), spacing: DS.Space.s), GridItem(.flexible())], spacing: DS.Space.s) {
            Tile(label: "Rendez-vous", value: Fmt.duration(schedule.blocks.filter { $0.kind == .event }.reduce(0) { $0 + $1.minutes }))
            Tile(label: "Tâches prévues", value: Fmt.duration(schedule.blocks.filter { $0.kind == .task }.reduce(0) { $0 + $1.minutes }))
            Tile(label: "Encore libre", value: Fmt.duration(budget.free), color: DS.Palette.positive)
            Tile(label: "Déjà fait", value: Fmt.duration(store.tasks(on: day).filter(\.isDone)
                .reduce(0) { $0 + ($1.actualMinutes ?? $1.durationMinutes) }))
        }

        if budget.unplaced > 0 {
            Button {
                router.present(.adjust(day: day, reorder: false))
            } label: {
                HStack(alignment: .top, spacing: DS.Space.m) {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(DS.Palette.negative)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Trop chargé aujourd'hui").font(.dsHeadline).foregroundStyle(DS.Palette.text)
                        Text("\(Fmt.duration(budget.unplaced)) de tâches ne tiennent plus dans le temps libre.")
                            .font(.dsCallout).foregroundStyle(DS.Palette.textSecondary)
                        Text("Voir la proposition").font(.system(.subheadline, weight: .semibold)).foregroundStyle(DS.Palette.accentText)
                    }
                    Spacer()
                }
                .dsCard(tint: DS.Palette.negative)
            }
            .buttonStyle(.plain)
        }
    }

    private func clock(_ minutes: Int) -> String {
        "\(minutes / 60) h" + (minutes % 60 == 0 ? "" : String(format: "%02d", minutes % 60))
    }

    private func hourLoads(schedule: DaySchedule, day: Date) -> [HourLoad] {
        let cal = store.calendar
        let start = store.preferences.dayStart / 60
        let end = max(start + 1, Int((Double(store.preferences.dayEnd) / 60).rounded(.up)))
        return (start..<end).map { hour in
            let from = cal.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
            let slot = TimeRange(start: from, end: from.addingTimeInterval(3600))
            var minutes = 0
            var best: (Int, Color) = (0, DS.Palette.track)
            for block in schedule.blocks where block.range.overlaps(slot) {
                let overlap = TimeRange(start: max(block.start, slot.start), end: min(block.end, slot.end)).minutes
                minutes += overlap
                if overlap > best.0 { best = (overlap, tint(of: block)) }
            }
            return HourLoad(hour: hour, minutes: minutes, tint: best.1)
        }
    }

    private func tint(of block: ScheduledBlock) -> Color {
        switch block.kind {
        case .event:
            guard let event = store.event(id: block.id) else { return DS.Palette.peach }
            return store.color(of: store.client(for: event)) ?? event.category.tint
        case .task:
            guard let task = store.task(id: block.id) else { return DS.Palette.mint }
            return store.color(of: store.client(for: task)) ?? task.category.tint
        }
    }
}

private struct ClientTotals: Identifiable {
    let client: PlanClient
    let totals: GroupTotals
    var id: UUID { client.id }
}

private struct Tile: View {
    let label: String
    let value: String
    var color: Color?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.dsMicro).foregroundStyle(DS.Palette.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
            Text(value).font(.system(.title3, weight: .light).monospacedDigit())
                .foregroundStyle(color ?? DS.Palette.text)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Space.m)
        .background(RoundedRectangle(cornerRadius: DS.Radius.control, style: .continuous)
            .fill(color.map { $0.opacity(0.10) } ?? DS.Palette.card))
        .accessibilityElement(children: .combine)
    }
}

private struct ClientTimeRow: View {
    let client: PlanClient
    let totals: GroupTotals
    let reasons: [String]
    let open: () -> Void

    var body: some View {
        let color = DS.Palette.client(client.colorIndex)
        let scale = max(1, max(totals.planned, totals.actual))
        let within = min(totals.actual, totals.planned)
        let over = max(0, totals.actual - totals.planned)

        Button(action: open) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(client.name).font(.system(.body, weight: .medium)).foregroundStyle(DS.Palette.text)
                    Spacer()
                    (Text(Fmt.duration(totals.actual)).foregroundStyle(DS.Palette.text)
                        + Text(" / \(Fmt.duration(totals.planned))").foregroundStyle(DS.Palette.textTertiary))
                        .font(.system(.body).monospacedDigit())
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(DS.Palette.fill)
                        HStack(spacing: 0) {
                            Rectangle().fill(color).frame(width: geo.size.width * CGFloat(within) / CGFloat(scale))
                            Rectangle().fill(DS.Palette.negative).frame(width: geo.size.width * CGFloat(over) / CGFloat(scale))
                        }
                        .clipShape(Capsule())
                    }
                }
                .frame(height: 10)
                if totals.overrun > 0 {
                    Text("\(Fmt.duration(totals.overrun)) de plus que prévu" + (reasons.isEmpty ? "." : " : " + reasons.prefix(2).joined(separator: ", ") + "."))
                        .font(.dsCaption)
                        .foregroundStyle(DS.Palette.negative)
                        .multilineTextAlignment(.leading)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(client.name) : \(Fmt.duration(totals.actual)) passées sur \(Fmt.duration(totals.planned)) prévues")
    }
}

private struct NeglectedCard: View {
    let client: PlanClient
    let days: Int
    let plan: () -> Void
    @State private var done = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("\(client.name) n'a eu aucun temps cette semaine").font(.dsHeadline)
            Text("Dernier contact il y a \(days) jours.").font(.dsCallout).foregroundStyle(DS.Palette.textSecondary)
            Button(done ? "Prévu pour le prochain jour travaillé" : "Prévoir 15 min") {
                plan()
                done = true
            }
            .buttonStyle(PillButtonStyle(prominent: !done))
            .disabled(done)
        }
        .dsCard(tint: DS.Palette.negative)
    }
}

private struct HourLoad: Identifiable {
    let hour: Int
    let minutes: Int
    let tint: Color
    var id: Int { hour }
}

private struct HourBars: View {
    let hours: [HourLoad]

    var body: some View {
        VStack(spacing: DS.Space.s) {
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(hours) { item in
                    let ratio = min(1, Double(item.minutes) / 60)
                    let over = item.minutes > 60
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(item.minutes == 0 ? DS.Palette.fill : (over ? DS.Palette.negative : item.tint))
                        .frame(height: max(12, 140 * ratio))
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("\(item.hour) h")
                        .accessibilityValue(item.minutes == 0 ? "libre" : "\(min(item.minutes, 60)) minutes occupées")
                }
            }
            .frame(height: 140, alignment: .bottom)
            HStack {
                ForEach(hours.filter { ($0.hour - (hours.first?.hour ?? 0)) % 3 == 0 }) { item in
                    Text("\(item.hour) h").font(.dsMicro).foregroundStyle(DS.Palette.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}
