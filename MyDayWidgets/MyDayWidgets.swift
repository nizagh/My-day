import AppIntents
import SwiftUI
import WidgetKit

// Widgets de MyDay (maquettes validées le 1er déc. 2026, page « Widgets »).
// 1. Solde (petit)  2. Mes 3 priorités (moyen, à cocher)  3. Écran verrouillé (au-dessus de l'heure, rond, rectangle).

@main
struct MyDayWidgetBundle: WidgetBundle {
    var body: some Widget {
        BalanceWidget()
        FocusWidget()
        LockWidget()
    }
}

// MARK: - Données

struct DayEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

/// Une entrée toutes les 15 minutes jusqu'à la fin de la journée : le solde baisse avec l'heure.
struct DayProvider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry {
        DayEntry(date: .now, snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
        completion(DayEntry(date: .now, snapshot: SharedStore.loadSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let now = Date()
        let snapshot = SharedStore.loadSnapshot()
        var entries = [DayEntry(date: now, snapshot: snapshot)]
        let calendar = Calendar.current
        let quarter = calendar.date(bySetting: .second, value: 0, of: now) ?? now
        var next = quarter.addingTimeInterval(TimeInterval(15 * 60 - (calendar.component(.minute, from: quarter) % 15) * 60))
        let limit = snapshot?.dayEnd ?? now.addingTimeInterval(3600)
        while next <= limit && entries.count < 60 {
            entries.append(DayEntry(date: next, snapshot: snapshot))
            next = next.addingTimeInterval(15 * 60)
        }
        // Demain matin, le résumé de la veille ne vaut plus : on redemande juste après minuit.
        let tomorrow = calendar.date(byAdding: .minute, value: 5, to: calendar.startOfDay(for: now.addingTimeInterval(86_400)))
        completion(Timeline(entries: entries, policy: .after(tomorrow ?? now.addingTimeInterval(3600))))
    }
}

// MARK: - 1. Solde

struct BalanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "fr.nizar.myday.balance", provider: DayProvider()) { entry in
            BalanceWidgetView(entry: entry)
                .containerBackground(WidgetPalette.background, for: .widget)
        }
        .configurationDisplayName("Solde")
        .description("Le temps qu'il te reste aujourd'hui et à qui il est promis.")
        .supportedFamilies([.systemSmall])
    }
}

struct BalanceWidgetView: View {
    let entry: DayEntry

    var body: some View {
        if let snap = entry.snapshot, snap.isSameDay(entry.date) {
            let balance = snap.balance(at: entry.date)
            let shares = snap.clientShares(at: entry.date)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(balance < 0 ? "À découvert" : "Il te reste")
                        .font(.system(size: 12))
                        .foregroundStyle(WidgetPalette.secondary)
                    Spacer()
                    Image(systemName: "hourglass")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(WidgetPalette.goldText)
                }
                Text(Fmt.balance(balance))
                    .font(.system(size: 40, weight: .light))
                    .monospacedDigit()
                    .tracking(-1.5)
                    .foregroundStyle(balance < 0 ? WidgetPalette.negative : WidgetPalette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let top = shares.first {
                    (Text("dont ") + Text("\(Fmt.duration(top.minutes)) pour \(top.name)").bold()
                        .foregroundStyle(WidgetPalette.client(top.colorIndex)))
                        .font(.system(size: 11))
                        .foregroundStyle(WidgetPalette.secondary)
                        .lineLimit(1)
                        .widgetSensitive(snap.hideDetails ?? false)
                }
                Spacer(minLength: 0)
                DayBar(snapshot: snap, date: entry.date, shares: shares)
                if let next = snap.next(at: entry.date) {
                    (Text(Fmt.time(next.start)).bold() + Text(" \(next.title)"))
                        .font(.system(size: 11))
                        .foregroundStyle(WidgetPalette.secondary)
                        .lineLimit(1)
                        .widgetSensitive(snap.hideDetails ?? false)
                }
            }
        } else {
            EmptyWidgetText()
        }
    }
}

/// Barre du jour : passé, réservé par client, autres, libre.
struct DayBar: View {
    let snapshot: WidgetSnapshot
    let date: Date
    let shares: [WidgetSnapshot.ClientShare]

    var body: some View {
        let spent = snapshot.spentMinutes(at: date)
        let free = snapshot.freeMinutes(at: date)
        let reserved = snapshot.reservedMinutes(at: date)
        let clients = shares.prefix(3)
        let other = max(0, reserved - clients.reduce(0) { $0 + $1.minutes })
        let total = max(1, spent + reserved + free)
        GeometryReader { geo in
            HStack(spacing: 2) {
                segment(spent, total, geo.size.width, WidgetPalette.track)
                ForEach(Array(clients.enumerated()), id: \.offset) { _, share in
                    segment(share.minutes, total, geo.size.width, WidgetPalette.client(share.colorIndex))
                }
                segment(other, total, geo.size.width, WidgetPalette.tertiary)
                segment(free, total, geo.size.width, WidgetPalette.track.opacity(0.5))
            }
            .clipShape(Capsule())
        }
        .frame(height: 6)
    }

    @ViewBuilder
    private func segment(_ minutes: Int, _ total: Int, _ width: CGFloat, _ color: Color) -> some View {
        if minutes > 0 {
            Rectangle().fill(color).frame(width: max(2, width * CGFloat(minutes) / CGFloat(total)))
        }
    }
}

// MARK: - 2. Mes 3 priorités

struct FocusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "fr.nizar.myday.focus", provider: DayProvider()) { entry in
            FocusWidgetView(entry: entry)
                .containerBackground(WidgetPalette.background, for: .widget)
        }
        .configurationDisplayName("Mes 3 priorités")
        .description("Tes 3 priorités du jour, à cocher directement.")
        .supportedFamilies([.systemMedium])
    }
}

struct FocusWidgetView: View {
    let entry: DayEntry

    var body: some View {
        if let snap = entry.snapshot, snap.isSameDay(entry.date) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Mes 3 priorités").font(.system(size: 15, weight: .semibold)).foregroundStyle(WidgetPalette.text)
                    Spacer()
                    if !snap.focus.isEmpty {
                        Text("\(snap.focus.filter(\.isDone).count) sur \(snap.focus.count)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(WidgetPalette.goldText)
                    }
                }
                .padding(.bottom, 4)
                if snap.focus.isEmpty {
                    Spacer()
                    Text("Aucune priorité choisie. Ouvre MyDay pour en choisir 3.")
                        .font(.system(size: 13))
                        .foregroundStyle(WidgetPalette.secondary)
                    Spacer()
                } else {
                    ForEach(snap.focus) { item in
                        FocusRowView(item: item, hide: snap.hideDetails ?? false)
                        if item.id != snap.focus.last?.id {
                            Rectangle().fill(WidgetPalette.track.opacity(0.5)).frame(height: 0.5)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        } else {
            EmptyWidgetText()
        }
    }
}

struct FocusRowView: View {
    let item: WidgetSnapshot.Focus
    var hide = false

    var body: some View {
        HStack(spacing: 10) {
            Text("\(item.rank)")
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(WidgetPalette.tertiary)
                .frame(width: 12)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(item.isDone ? WidgetPalette.tertiary : WidgetPalette.text)
                    .strikethrough(item.isDone)
                    .lineLimit(1)
                Text(item.meta)
                    .font(.system(size: 11))
                    .foregroundStyle(item.isDone || item.colorIndex == nil ? WidgetPalette.tertiary : WidgetPalette.client(item.colorIndex))
                    .lineLimit(1)
            }
            .widgetSensitive(hide)
            Spacer(minLength: 4)
            Button(intent: ToggleFocusIntent(taskID: item.id)) {
                ZStack {
                    Circle().strokeBorder(item.isDone ? Color.clear : WidgetPalette.track, lineWidth: 1.5)
                    if item.isDone {
                        Circle().fill(WidgetPalette.gold)
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(WidgetPalette.onGold)
                    }
                }
                .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.isDone ? "Décocher « \(item.title) »" : "Cocher « \(item.title) »")
        }
        .padding(.vertical, 5)
    }
}

// MARK: - 3. Écran verrouillé

struct LockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "fr.nizar.myday.lock", provider: DayProvider()) { entry in
            LockWidgetView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("MyDay")
        .description("Ton solde du jour et la prochaine chose à faire.")
        .supportedFamilies([.accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

struct LockWidgetView: View {
    let entry: DayEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let snap = entry.snapshot, snap.isSameDay(entry.date) {
            let balance = snap.balance(at: entry.date)
            switch family {
            case .accessoryInline:
                let followUps = snap.followUps
                Label(followUps > 0
                      ? "\(Fmt.balance(balance)) libres · \(followUps) relance\(followUps > 1 ? "s" : "")"
                      : "\(Fmt.balance(balance)) libres",
                      systemImage: "hourglass")
            case .accessoryCircular:
                let total = max(1, snap.totalMinutes)
                Gauge(value: Double(max(0, min(total, balance))), in: 0...Double(total)) {
                    Image(systemName: "hourglass")
                } currentValueLabel: {
                    Text(compact(balance)).font(.system(size: 13, weight: .bold)).minimumScaleFactor(0.6)
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .widgetAccentable()
            default:
                if let next = snap.next(at: entry.date) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(next.start <= entry.date ? "En cours · jusqu'à \(Fmt.time(next.end))" : "Prochain · \(Fmt.time(next.start))")
                            .font(.system(size: 12, weight: .semibold))
                            .opacity(0.8)
                        Text(next.title).font(.system(size: 15, weight: .bold)).lineLimit(1)
                            .widgetSensitive(snap.hideDetails ?? false)
                        if next.travelMinutes > 0, next.start > entry.date {
                            Text("Partir à \(Fmt.time(next.start.addingTimeInterval(TimeInterval(-next.travelMinutes * 60))))")
                                .font(.system(size: 12)).opacity(0.8)
                        } else {
                            Text("\(Fmt.balance(balance)) libres aujourd'hui").font(.system(size: 12)).opacity(0.8)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("MyDay").font(.system(size: 12, weight: .semibold)).opacity(0.8)
                        Text("Plus rien de prévu").font(.system(size: 15, weight: .bold))
                        Text("\(Fmt.balance(balance)) libres").font(.system(size: 12)).opacity(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            switch family {
            case .accessoryInline: Label("Ouvre MyDay", systemImage: "hourglass")
            case .accessoryCircular: Image(systemName: "hourglass").font(.title2)
            default: Text("Ouvre MyDay pour préparer ta journée").font(.system(size: 13, weight: .semibold))
            }
        }
    }

    /// « 2h40 » ou « 45m » pour le petit rond.
    private func compact(_ minutes: Int) -> String {
        let m = abs(minutes)
        let text = m >= 60 ? "\(m / 60)h\(m % 60 == 0 ? "" : String(format: "%02d", m % 60))" : "\(m)m"
        return minutes < 0 ? "−" + text : text
    }
}

/// Quand l'app n'a pas encore préparé la journée.
struct EmptyWidgetText: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "hourglass").foregroundStyle(WidgetPalette.goldText)
            Text("Ouvre MyDay pour préparer ta journée.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(WidgetPalette.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
