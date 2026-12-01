import Foundation

/// Un rendez-vous lu dans un fichier ICS (calendrier Outlook publié).
struct ICSEvent: Sendable, Equatable {
    var uid: String
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool
    var isCancelled: Bool
    var isFree: Bool
    /// Pour une modification d'une seule occurrence d'une série.
    var recurrenceID: Date?
    var rule: ICSRule?
    var exceptions: [Date]
    /// Fuseau dans lequel la série se répète (pour les changements d'heure).
    var timeZone: TimeZone
}

/// Règle de répétition (RRULE), pour les cas courants d'Outlook.
struct ICSRule: Sendable, Equatable {
    enum Frequency: String, Sendable { case daily = "DAILY", weekly = "WEEKLY", monthly = "MONTHLY", yearly = "YEARLY" }

    var frequency: Frequency
    var interval: Int = 1
    var count: Int?
    var until: Date?
    /// Jours (1 = dimanche … 7 = samedi) avec rang éventuel dans le mois (1 = premier, -1 = dernier).
    var byDay: [(weekday: Int, ordinal: Int?)] = []
    var byMonthDay: [Int] = []

    static func == (lhs: ICSRule, rhs: ICSRule) -> Bool {
        lhs.frequency == rhs.frequency && lhs.interval == rhs.interval && lhs.count == rhs.count
            && lhs.until == rhs.until && lhs.byMonthDay == rhs.byMonthDay
            && lhs.byDay.map(\.weekday) == rhs.byDay.map(\.weekday) && lhs.byDay.map(\.ordinal) == rhs.byDay.map(\.ordinal)
    }
}

/// Une occurrence concrète, prête à afficher.
struct ICSOccurrence: Sendable, Equatable {
    /// Identifiant stable : UID + heure de début d'origine.
    var id: String
    var title: String
    var start: Date
    var end: Date
}

/// Lecture d'un calendrier ICS (format iCalendar) : rendez-vous, répétitions, exceptions, annulations.
enum ICSParser {
    // MARK: - Lecture

    static func parse(_ text: String) -> [ICSEvent] {
        var events: [ICSEvent] = []
        var current: [(name: String, params: [String: String], value: String)]?
        var depth = 0 // composants imbriqués (VALARM…) à ignorer

        for line in unfold(text) {
            let upper = line.uppercased()
            if upper == "BEGIN:VEVENT" { current = []; depth = 0; continue }
            if current != nil && upper.hasPrefix("BEGIN:") { depth += 1; continue }
            if current != nil && upper.hasPrefix("END:") && upper != "END:VEVENT" { depth = max(0, depth - 1); continue }
            if upper == "END:VEVENT" {
                if let props = current, let event = makeEvent(props) { events.append(event) }
                current = nil
                continue
            }
            if current != nil && depth == 0, let prop = property(line) { current?.append(prop) }
        }
        return events
    }

    /// Lignes « dépliées » : une ligne qui commence par un espace continue la précédente.
    static func unfold(_ text: String) -> [String] {
        var lines: [String] = []
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n") {
            if (raw.hasPrefix(" ") || raw.hasPrefix("\t")), !lines.isEmpty {
                lines[lines.count - 1] += raw.dropFirst()
            } else if !raw.isEmpty {
                lines.append(raw)
            }
        }
        return lines
    }

    static func property(_ line: String) -> (name: String, params: [String: String], value: String)? {
        // Le nom et les paramètres s'arrêtent au premier « : » hors guillemets.
        var inQuotes = false
        var splitIndex: String.Index?
        for index in line.indices {
            let c = line[index]
            if c == "\"" { inQuotes.toggle() }
            if c == ":" && !inQuotes { splitIndex = index; break }
        }
        guard let splitIndex else { return nil }
        let head = String(line[..<splitIndex])
        let value = String(line[line.index(after: splitIndex)...])
        var parts = head.components(separatedBy: ";")
        let name = parts.removeFirst().uppercased()
        var params: [String: String] = [:]
        for part in parts {
            let kv = part.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 { params[kv[0].uppercased()] = kv[1].trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
        }
        return (name, params, value)
    }

    private static func makeEvent(_ props: [(name: String, params: [String: String], value: String)]) -> ICSEvent? {
        func first(_ name: String) -> (name: String, params: [String: String], value: String)? {
            props.first { $0.name == name }
        }
        guard let startProp = first("DTSTART"), let start = date(startProp.value, params: startProp.params) else { return nil }
        let isAllDay = startProp.params["VALUE"]?.uppercased() == "DATE" || startProp.value.count == 8
        let zone = timeZone(startProp.params["TZID"]) ?? (startProp.value.hasSuffix("Z") ? TimeZone(identifier: "UTC")! : .current)

        var end: Date
        if let endProp = first("DTEND"), let e = date(endProp.value, params: endProp.params) {
            end = e
        } else if let dur = first("DURATION"), let seconds = duration(dur.value) {
            end = start.addingTimeInterval(seconds)
        } else {
            end = isAllDay ? start.addingTimeInterval(86_400) : start
        }
        if end < start { end = start }

        let title = unescape(first("SUMMARY")?.value ?? "Rendez-vous")
        let status = first("STATUS")?.value.uppercased() ?? ""
        let lowerTitle = title.lowercased()
        let cancelled = status == "CANCELLED" || lowerTitle.hasPrefix("annulé") || lowerTitle.hasPrefix("annule")
            || lowerTitle.hasPrefix("canceled") || lowerTitle.hasPrefix("cancelled")
        let busy = first("X-MICROSOFT-CDO-BUSYSTATUS")?.value.uppercased()
        let isFree = busy == "FREE" || first("TRANSP")?.value.uppercased() == "TRANSPARENT"

        var exceptions: [Date] = []
        for prop in props where prop.name == "EXDATE" {
            for part in prop.value.components(separatedBy: ",") {
                if let d = date(part, params: prop.params) { exceptions.append(d) }
            }
        }
        let recurrenceID = first("RECURRENCE-ID").flatMap { date($0.value, params: $0.params) }
        let rule = first("RRULE").flatMap { parseRule($0.value) }

        return ICSEvent(uid: first("UID")?.value ?? UUID().uuidString, title: title, start: start, end: end,
                        isAllDay: isAllDay, isCancelled: cancelled, isFree: isFree, recurrenceID: recurrenceID,
                        rule: rule, exceptions: exceptions, timeZone: zone)
    }

    static func unescape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\n", with: " ").replacingOccurrences(of: "\\N", with: " ")
            .replacingOccurrences(of: "\\,", with: ",").replacingOccurrences(of: "\\;", with: ";")
            .replacingOccurrences(of: "\\\\", with: "\\").trimmingCharacters(in: .whitespaces)
    }

    // MARK: - Dates

    /// « 20261130T100000Z » (UTC), « 20261130T100000 » (avec TZID ou heure locale), « 20261130 » (journée).
    static func date(_ raw: String, params: [String: String]) -> Date? {
        let value = raw.trimmingCharacters(in: .whitespaces)
        let digits = value.replacingOccurrences(of: "T", with: "").replacingOccurrences(of: "Z", with: "")
        guard digits.allSatisfy(\.isNumber), digits.count == 8 || digits.count == 14 else { return nil }
        func num(_ from: Int, _ len: Int) -> Int {
            let s = digits.index(digits.startIndex, offsetBy: from)
            return Int(digits[s..<digits.index(s, offsetBy: len)]) ?? 0
        }
        var comps = DateComponents(year: num(0, 4), month: num(4, 2), day: num(6, 2))
        if digits.count == 14 {
            comps.hour = num(8, 2); comps.minute = num(10, 2); comps.second = num(12, 2)
        }
        var cal = Calendar(identifier: .gregorian)
        if value.hasSuffix("Z") {
            cal.timeZone = TimeZone(identifier: "UTC")!
        } else {
            cal.timeZone = timeZone(params["TZID"]) ?? .current
        }
        return cal.date(from: comps)
    }

    /// Fuseau IANA (« Europe/Paris ») ou nom Windows utilisé par Outlook (« Romance Standard Time »).
    static func timeZone(_ id: String?) -> TimeZone? {
        guard let id, !id.isEmpty else { return nil }
        if let tz = TimeZone(identifier: id) { return tz }
        let windows: [String: String] = [
            "Romance Standard Time": "Europe/Paris",
            "W. Europe Standard Time": "Europe/Berlin",
            "Central Europe Standard Time": "Europe/Budapest",
            "Central European Standard Time": "Europe/Warsaw",
            "GMT Standard Time": "Europe/London",
            "Greenwich Standard Time": "Atlantic/Reykjavik",
            "UTC": "UTC",
            "Coordinated Universal Time": "UTC",
            "W. Central Africa Standard Time": "Africa/Lagos",
            "Morocco Standard Time": "Africa/Casablanca",
            "E. Europe Standard Time": "Europe/Chisinau",
            "FLE Standard Time": "Europe/Kiev",
            "GTB Standard Time": "Europe/Bucharest",
            "Russian Standard Time": "Europe/Moscow",
            "Arabian Standard Time": "Asia/Dubai",
            "Eastern Standard Time": "America/New_York",
            "Central Standard Time": "America/Chicago",
            "Mountain Standard Time": "America/Denver",
            "Pacific Standard Time": "America/Los_Angeles",
            "Canada Central Standard Time": "America/Regina",
            "Tokyo Standard Time": "Asia/Tokyo",
            "China Standard Time": "Asia/Shanghai",
            "India Standard Time": "Asia/Kolkata",
            "AUS Eastern Standard Time": "Australia/Sydney",
        ]
        if let mapped = windows[id] { return TimeZone(identifier: mapped) }
        // Libellés du type « (UTC+01:00) Brussels, Copenhagen, Madrid, Paris ».
        if id.contains("Paris") || id.contains("Brussels") { return TimeZone(identifier: "Europe/Paris") }
        return nil
    }

    /// Durée ISO 8601 (« PT1H30M », « P1D »).
    static func duration(_ raw: String) -> TimeInterval? {
        var total: TimeInterval = 0
        var number = ""
        var inTime = false
        for c in raw.uppercased() {
            switch c {
            case "P", "+": continue
            case "-": return nil
            case "T": inTime = true
            case "0"..."9": number.append(c)
            default:
                guard let n = Double(number) else { return nil }
                switch c {
                case "W": total += n * 7 * 86_400
                case "D": total += n * 86_400
                case "H": total += n * 3_600
                case "M": total += inTime ? n * 60 : n * 30 * 86_400
                case "S": total += n
                default: return nil
                }
                number = ""
            }
        }
        return total
    }

    static func parseRule(_ raw: String) -> ICSRule? {
        var parts: [String: String] = [:]
        for item in raw.components(separatedBy: ";") {
            let kv = item.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 { parts[kv[0].uppercased()] = kv[1].uppercased() }
        }
        guard let freq = parts["FREQ"].flatMap(ICSRule.Frequency.init(rawValue:)) else { return nil }
        var rule = ICSRule(frequency: freq)
        rule.interval = max(1, Int(parts["INTERVAL"] ?? "1") ?? 1)
        rule.count = parts["COUNT"].flatMap { Int($0) }
        rule.until = parts["UNTIL"].flatMap { date($0, params: [:]) }
        let names = ["SU": 1, "MO": 2, "TU": 3, "WE": 4, "TH": 5, "FR": 6, "SA": 7]
        if let byDay = parts["BYDAY"] {
            for token in byDay.components(separatedBy: ",") {
                let code = String(token.suffix(2))
                guard let weekday = names[code] else { continue }
                let ordinal = Int(token.dropLast(2))
                rule.byDay.append((weekday, ordinal))
            }
        }
        if let byMonthDay = parts["BYMONTHDAY"] {
            rule.byMonthDay = byMonthDay.components(separatedBy: ",").compactMap { Int($0) }
        }
        return rule
    }

    // MARK: - Occurrences

    /// Occurrences entre `from` et `to` : séries dépliées, exceptions retirées, modifications appliquées,
    /// rendez-vous annulés, libres ou sur la journée entière écartés.
    static func occurrences(_ events: [ICSEvent], from: Date, to: Date) -> [ICSOccurrence] {
        // Modifications ponctuelles d'une série : UID + début d'origine → nouvel événement.
        var overrides: [String: ICSEvent] = [:]
        for event in events {
            if let rid = event.recurrenceID { overrides[key(event.uid, rid)] = event }
        }

        var result: [ICSOccurrence] = []
        for event in events where event.recurrenceID == nil {
            let duration = event.end.timeIntervalSince(event.start)
            for start in starts(of: event, until: to) {
                let id = key(event.uid, start)
                if event.exceptions.contains(where: { abs($0.timeIntervalSince(start)) < 60 }) { continue }
                var occurrence = event
                occurrence.start = start
                occurrence.end = start.addingTimeInterval(duration)
                if let changed = overrides.removeValue(forKey: id) { occurrence = changed }
                guard include(occurrence), occurrence.end > from, occurrence.start < to else { continue }
                result.append(ICSOccurrence(id: id, title: occurrence.title, start: occurrence.start, end: occurrence.end))
            }
        }
        // Modifications dont la série n'a pas été trouvée (ou déplacées dans la fenêtre).
        for (id, event) in overrides where include(event) && event.end > from && event.start < to {
            result.append(ICSOccurrence(id: id, title: event.title, start: event.start, end: event.end))
        }
        return result.sorted { $0.start < $1.start }
    }

    private static func include(_ event: ICSEvent) -> Bool {
        !event.isCancelled && !event.isAllDay && !event.isFree && event.end > event.start
    }

    private static func key(_ uid: String, _ date: Date) -> String {
        "\(uid)|\(Int(date.timeIntervalSince1970))"
    }

    /// Débuts successifs d'un rendez-vous (une seule fois s'il ne se répète pas). Limité pour rester rapide.
    static func starts(of event: ICSEvent, until limit: Date) -> [Date] {
        guard let rule = event.rule else { return [event.start] }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = event.timeZone
        cal.firstWeekday = 2
        let end = min(limit, rule.until ?? limit)
        let maxCount = rule.count ?? Int.max
        let time = cal.dateComponents([.hour, .minute, .second], from: event.start)
        var result: [Date] = []

        func at(_ day: Date) -> Date? {
            cal.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: time.second ?? 0, of: day)
        }
        func add(_ date: Date) -> Bool {
            guard date >= event.start else { return true }
            guard date <= end, result.count < maxCount else { return false }
            result.append(date)
            return true
        }

        var period = 0
        var guardCount = 0
        outer: while guardCount < 2_000 {
            guardCount += 1
            switch rule.frequency {
            case .daily:
                guard let day = cal.date(byAdding: .day, value: period * rule.interval, to: event.start) else { break outer }
                if !rule.byDay.isEmpty && !rule.byDay.contains(where: { $0.weekday == cal.component(.weekday, from: day) }) {
                    if day > end { break outer }
                } else if !add(day) { break outer }
            case .weekly:
                guard let weekStart = cal.dateInterval(of: .weekOfYear, for: event.start)?.start,
                      let week = cal.date(byAdding: .weekOfYear, value: period * rule.interval, to: weekStart)
                else { break outer }
                if week > end { break outer }
                let days = rule.byDay.isEmpty ? [cal.component(.weekday, from: event.start)] : rule.byDay.map(\.weekday)
                var dates: [Date] = []
                for weekday in days {
                    let offset = (weekday - cal.firstWeekday + 7) % 7
                    if let d = cal.date(byAdding: .day, value: offset, to: week), let t = at(d) { dates.append(t) }
                }
                for d in dates.sorted() where !add(d) { break outer }
            case .monthly:
                guard let monthBase = cal.date(from: cal.dateComponents([.year, .month], from: event.start)),
                      let month = cal.date(byAdding: .month, value: period * rule.interval, to: monthBase)
                else { break outer }
                if month > end { break outer }
                var dates: [Date] = []
                if !rule.byDay.isEmpty {
                    for item in rule.byDay {
                        if let d = nthWeekday(item.weekday, ordinal: item.ordinal ?? 1, inMonth: month, calendar: cal),
                           let t = at(d) { dates.append(t) }
                    }
                } else {
                    let days = rule.byMonthDay.isEmpty ? [cal.component(.day, from: event.start)] : rule.byMonthDay
                    let count = cal.range(of: .day, in: .month, for: month)?.count ?? 28
                    for day in days {
                        let real = day < 0 ? count + day + 1 : day
                        guard real >= 1, real <= count,
                              let d = cal.date(byAdding: .day, value: real - 1, to: month), let t = at(d) else { continue }
                        dates.append(t)
                    }
                }
                for d in dates.sorted() where !add(d) { break outer }
            case .yearly:
                guard let d = cal.date(byAdding: .year, value: period * rule.interval, to: event.start) else { break outer }
                if !add(d) { break outer }
            }
            period += 1
        }
        return result
    }

    /// N-ième jour de la semaine d'un mois (ordinal négatif : en partant de la fin).
    static func nthWeekday(_ weekday: Int, ordinal: Int, inMonth month: Date, calendar cal: Calendar) -> Date? {
        guard let days = cal.range(of: .day, in: .month, for: month) else { return nil }
        let matching = days.compactMap { day -> Date? in
            guard let d = cal.date(byAdding: .day, value: day - 1, to: month) else { return nil }
            return cal.component(.weekday, from: d) == weekday ? d : nil
        }
        if ordinal > 0, ordinal <= matching.count { return matching[ordinal - 1] }
        if ordinal < 0, -ordinal <= matching.count { return matching[matching.count + ordinal] }
        return nil
    }
}
