import Foundation

/// Mise en forme des dates et durées, toujours en français.
enum Fmt {
    static let locale = Locale(identifier: "fr_FR")

    /// « 09:05 »
    static func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: locale).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
    }

    /// « lundi 30 novembre »
    static func longDay(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: locale).weekday(.wide).day().month(.wide))
    }

    /// « lun. »
    static func shortWeekday(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: locale).weekday(.abbreviated))
    }

    /// « 30 »
    static func dayNumber(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: locale).day())
    }

    /// « novembre 2026 »
    static func monthYear(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: locale).month(.wide).year())
    }

    /// « aujourd'hui », « demain », « hier » ou « mardi 1 décembre ».
    static func relativeDay(_ date: Date, now: Date, calendar: Calendar) -> String {
        let a = calendar.startOfDay(for: date), b = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: b, to: a).day ?? 0
        switch days {
        case 0: return "aujourd'hui"
        case 1: return "demain"
        case 2: return "après-demain"
        case -1: return "hier"
        default: return longDay(date)
        }
    }

    /// « 45 min », « 1 h », « 1 h 30 »
    static func duration(_ minutes: Int) -> String {
        let m = max(0, minutes)
        if m < 60 { return "\(m) min" }
        let h = m / 60, r = m % 60
        return r == 0 ? "\(h) h" : "\(h) h \(String(format: "%02d", r))"
    }

    /// « − 45 min », « + 30 min » (montant d'un relevé de temps).
    static func signed(_ minutes: Int) -> String {
        minutes < 0 ? "− \(duration(-minutes))" : "+ \(duration(minutes))"
    }

    /// Solde : « 2 h 40 », ou « − 45 min » quand on est à découvert.
    static func balance(_ minutes: Int) -> String {
        minutes < 0 ? "− \(duration(-minutes))" : duration(minutes)
    }

    /// Met une majuscule à la première lettre.
    static func capitalized(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }
}
