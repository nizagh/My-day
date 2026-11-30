import SwiftUI

/// « Mon temps » : la journée heure par heure, le temps prévu, libre et sans créneau, les surcharges.
/// Tous les chiffres viennent des tâches et rendez-vous réels (aucune donnée inventée).
struct MyTimeView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @State private var mode = Mode.day

    enum Mode: String, CaseIterable {
        case day = "Jour", week = "Semaine"
    }

    var body: some View {
        let day = store.today
        let schedule = store.schedule(for: day)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xl) {
                    ScreenTitle(title: "Mon temps",
                                subtitle: mode == .day
                                    ? "Aujourd'hui, de \(clock(store.preferences.dayStart)) à \(clock(store.preferences.dayEnd))"
                                    : "Cette semaine")

                    Picker("Affichage", selection: $mode.animation(DS.Motion.spring)) {
                        ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 220)

                    if mode == .day {
                        HourBars(hours: hourLoads(schedule: schedule, day: day))
                        statGrid(schedule: schedule, day: day)
                    } else {
                        WeekBars(days: weekLoads())
                    }

                    if let insight = overloadInsight(schedule: schedule, day: day) {
                        InsightCard(title: insight.title, text: insight.text, action: insight.action) {
                            router.present(.adjust(day: day, reorder: false))
                        }
                    }

                    Button {
                        router.present(.evening)
                    } label: {
                        Label("Bilan du soir", systemImage: "moon.stars")
                    }
                    .buttonStyle(GoldButtonStyle())
                }
                .padding(.horizontal, DS.Space.screen)
                .padding(.top, DS.Space.s)
                .padding(.bottom, 140)
            }
            .scrollIndicators(.hidden)
            .background(ScreenBackground(glow: DS.Palette.slate, secondGlow: DS.Palette.sage))
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func clock(_ minutes: Int) -> String { "\(minutes / 60) h" + (minutes % 60 == 0 ? "" : String(format: "%02d", minutes % 60)) }

    // MARK: - Calculs

    /// Charge de chaque heure de la journée (en minutes occupées), avec la teinte dominante.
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
        case .event: store.event(id: block.id)?.category.tint ?? DS.Palette.copper
        case .task: store.task(id: block.id)?.category.tint ?? DS.Palette.sage
        }
    }

    private func weekLoads() -> [DayLoad] {
        let cal = store.calendar
        let start = cal.dateInterval(of: .weekOfYear, for: store.today)?.start ?? store.today
        let capacity = max(1, store.preferences.dayEnd - store.preferences.dayStart)
        return (0..<7).compactMap { offset in
            guard let day = cal.date(byAdding: .day, value: offset, to: start) else { return nil }
            let events = store.events(on: day).reduce(0) { $0 + Int($1.end.timeIntervalSince($1.start) / 60) }
            let tasks = store.tasks(on: day).reduce(0) { $0 + $1.durationMinutes }
            return DayLoad(day: day, planned: events + tasks, capacity: capacity,
                           isToday: cal.isDate(day, inSameDayAs: store.today))
        }
    }

    @ViewBuilder
    private func statGrid(schedule: DaySchedule, day: Date) -> some View {
        let events = schedule.blocks.filter { $0.kind == .event }.reduce(0) { $0 + $1.minutes }
        let tasks = schedule.blocks.filter { $0.kind == .task }.reduce(0) { $0 + $1.minutes }
        let done = store.tasks(on: day).filter(\.isDone).reduce(0) { $0 + $1.durationMinutes }
        LazyVGrid(columns: [GridItem(.flexible(), spacing: DS.Space.m), GridItem(.flexible())], spacing: DS.Space.m) {
            StatTile(label: "Rendez-vous", value: Fmt.duration(events))
            StatTile(label: "Tâches prévues", value: Fmt.duration(tasks))
            StatTile(label: "Encore libre", value: Fmt.duration(schedule.freeMinutes))
            StatTile(label: "Déjà fait (estimé)", value: Fmt.duration(done))
        }
    }

    private func overloadInsight(schedule: DaySchedule, day: Date) -> Insight? {
        let missing = schedule.unplaced.reduce(0) { $0 + $1.duration }
        if missing > 0 {
            let count = schedule.unplaced.count
            let what = count == 1 ? "1 tâche" : "\(count) tâches"
            let verb = count == 1 ? "tient" : "tiennent"
            return Insight(title: "Trop chargé aujourd'hui",
                           text: "\(what) (\(Fmt.duration(missing))) ne \(verb) plus dans le temps libre.",
                           action: "Voir la proposition")
        }
        // Rendez-vous qui se chevauchent.
        let events = schedule.blocks.filter { $0.kind == .event }
        for (i, a) in events.enumerated() {
            if let b = events.dropFirst(i + 1).first(where: { $0.range.overlaps(a.range) }) {
                return Insight(title: "Deux rendez-vous se chevauchent",
                               text: "« \(a.title) » et « \(b.title) » à \(Fmt.time(max(a.start, b.start))).",
                               action: nil)
            }
        }
        return nil
    }
}

private struct Insight {
    let title: String
    let text: String
    let action: String?
}

private struct HourLoad: Identifiable {
    let hour: Int
    let minutes: Int
    let tint: Color
    var id: Int { hour }
}

private struct DayLoad: Identifiable {
    let day: Date
    let planned: Int
    let capacity: Int
    let isToday: Bool
    var id: Date { day }
}

private struct HourBars: View {
    let hours: [HourLoad]

    var body: some View {
        VStack(spacing: DS.Space.s) {
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(hours) { item in
                    let ratio = min(1, Double(item.minutes) / 60)
                    let over = item.minutes > 60
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(item.minutes == 0
                              ? AnyShapeStyle(DS.Palette.fill)
                              : AnyShapeStyle(LinearGradient(colors: [(over ? DS.Palette.overload : item.tint).opacity(0.9),
                                                                      (over ? DS.Palette.overload : item.tint).opacity(0.35)],
                                                             startPoint: .top, endPoint: .bottom)))
                        .frame(height: max(14, 150 * ratio))
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("\(item.hour) h")
                        .accessibilityValue(item.minutes == 0 ? "libre" : "\(min(item.minutes, 60)) minutes occupées")
                }
            }
            .frame(height: 150, alignment: .bottom)
            HStack {
                ForEach(Array(hours.enumerated()), id: \.offset) { index, item in
                    if index % 3 == 0 {
                        Text("\(item.hour) h").font(.dsMicro).foregroundStyle(DS.Palette.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }
}

private struct WeekBars: View {
    let days: [DayLoad]

    var body: some View {
        HStack(alignment: .bottom, spacing: DS.Space.s) {
            ForEach(days) { item in
                let ratio = Double(item.planned) / Double(item.capacity)
                VStack(spacing: 6) {
                    Text(item.planned == 0 ? "" : Fmt.duration(item.planned))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(DS.Palette.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(ratio > 1 ? DS.Palette.overload : (item.isToday ? DS.Palette.gold : DS.Palette.slate))
                        .opacity(item.planned == 0 ? 0.2 : 0.85)
                        .frame(height: max(10, 150 * min(1, ratio)))
                    Text(Fmt.capitalized(Fmt.shortWeekday(item.day).replacingOccurrences(of: ".", with: "")))
                        .font(.dsMicro)
                        .foregroundStyle(item.isToday ? DS.Palette.text : DS.Palette.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(height: 200, alignment: .bottom)
    }
}

private struct StatTile: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
            Text(value).font(.system(.title2, weight: .semibold)).monospacedDigit()
        }
        .dsCard(padding: DS.Space.l)
        .accessibilityElement(children: .combine)
    }
}

private struct InsightCard: View {
    let title: String
    let text: String
    let action: String?
    let onAction: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: DS.Space.m) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(DS.Palette.overload)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.dsHeadline)
                Text(text).font(.dsCallout).foregroundStyle(DS.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let action {
                    Button(action, action: onAction)
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(DS.Palette.accentText)
                        .padding(.top, 2)
                }
            }
        }
        .dsCard()
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
            .strokeBorder(DS.Palette.overload.opacity(0.35), lineWidth: 1))
    }
}
