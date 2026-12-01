import SwiftUI

/// Bande de la semaine (lundi → dimanche) avec des points de couleur pour chaque jour chargé.
struct WeekStrip: View {
    let selected: Date
    let today: Date
    let calendar: Calendar
    /// Couleurs des points d'un jour (4 au plus).
    let dots: (Date) -> [Color]
    let onSelect: (Date) -> Void

    private var days: [Date] {
        let start = calendar.dateInterval(of: .weekOfYear, for: selected)?.start ?? calendar.startOfDay(for: selected)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                let isSelected = calendar.isDate(day, inSameDayAs: selected)
                let isToday = calendar.isDate(day, inSameDayAs: today)
                Button {
                    onSelect(day)
                } label: {
                    VStack(spacing: 6) {
                        Text(Fmt.capitalized(Fmt.shortWeekday(day).replacingOccurrences(of: ".", with: "")))
                            .font(.dsMicro)
                            .foregroundStyle(DS.Palette.textSecondary)
                        Text(Fmt.dayNumber(day))
                            .font(.system(.body, weight: isSelected || isToday ? .semibold : .regular))
                            .foregroundStyle(isToday && !isSelected ? DS.Palette.accentText : DS.Palette.text)
                            .frame(width: 34, height: 34)
                            .background {
                                if isSelected {
                                    Circle().fill(DS.Palette.positive.opacity(0.22))
                                        .overlay(Circle().strokeBorder(DS.Palette.positive.opacity(0.55), lineWidth: 1))
                                }
                            }
                        HStack(spacing: 2) {
                            ForEach(Array(dots(day).prefix(4).enumerated()), id: \.offset) { _, color in
                                Circle().fill(color).frame(width: 5, height: 5)
                            }
                        }
                        .frame(height: 5)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Fmt.longDay(day))
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .sensoryFeedback(.selection, trigger: selected)
    }
}

extension PlannerStore {
    /// Points de couleur d'un jour pour la bande de la semaine.
    func dotColors(on day: Date) -> [Color] {
        events(on: day).map(\.category.tint) + tasks(on: day).filter { !$0.isDone }.map(\.category.tint)
    }
}
