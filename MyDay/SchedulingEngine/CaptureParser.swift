import Foundation

/// Ce que la saisie rapide a compris d'une phrase.
struct ParsedCapture: Sendable, Equatable {
    var title: String
    /// Jour reconnu (début de journée), sinon `nil`.
    var day: Date?
    /// Heure reconnue, en minutes depuis minuit.
    var time: Int?
    var window: DayWindow?
    /// Durée reconnue, en minutes.
    var duration: Int?
    var priority: TaskPriority?
}

/// Lecture d'une phrase en français, par règles (pas d'IA) :
/// « Acheter du lait demain après le travail » → action, jour, moment.
enum CaptureParser {
    private static let weekdays = ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"]

    static func parse(_ input: String, now: Date, calendar: Calendar) -> ParsedCapture {
        // Même longueur entre le texte d'origine et sa version simplifiée (minuscules, sans accents),
        // pour pouvoir retirer les morceaux reconnus du titre.
        let original = input.precomposedStringWithCanonicalMapping
        let folded = original.lowercased()
            .folding(options: [.diacriticInsensitive], locale: Locale(identifier: "fr_FR"))
            .replacingOccurrences(of: "’", with: "'")
        let usable = (folded as NSString).length == (original as NSString).length
        let text = usable ? folded : original.lowercased()

        var result = ParsedCapture(title: "")
        var removed: [NSRange] = []
        let today = calendar.startOfDay(for: now)

        func match(_ pattern: String) -> NSTextCheckingResult? {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
            let found = regex.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
            return found.first { candidate in !removed.contains { NSIntersectionRange($0, candidate.range).length > 0 } }
        }
        func group(_ m: NSTextCheckingResult, _ i: Int) -> String? {
            let r = m.range(at: i)
            guard r.location != NSNotFound else { return nil }
            return (text as NSString).substring(with: r)
        }
        func addDays(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: today) ?? today }

        // Priorité
        if let m = match(#"\b(tres urgent|urgente?|asap)\b"#) {
            result.priority = .urgent; removed.append(m.range)
        } else if let m = match(#"\b(importante?|prioritaire)\b"#) {
            result.priority = .high; removed.append(m.range)
        }

        // Moment de la journée (avant le jour : « ce soir » donne aussi le jour)
        if let m = match(#"\bapres (le|mon) (travail|boulot|bureau)\b"#) {
            result.window = .afterWork; removed.append(m.range)
        }
        if let m = match(#"\b(ce|cet) (soir|matin|apres-midi|aprem)\b"#) {
            result.day = today
            switch group(m, 2) {
            case "soir": result.window = result.window ?? .evening
            case "matin": result.window = result.window ?? .morning
            default: result.window = result.window ?? .afternoon
            }
            removed.append(m.range)
        }

        // Jour
        if let m = match(#"\b(aujourd'hui|aujourdhui|apres-demain|apres demain|demain)\b"#) {
            switch group(m, 1) {
            case "demain": result.day = addDays(1)
            case "apres-demain", "apres demain": result.day = addDays(2)
            default: result.day = today
            }
            removed.append(m.range)
        } else if let m = match(#"\b(lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche)( prochain)?\b"#),
                  let name = group(m, 1), let target = weekdays.firstIndex(of: name) {
            let current = calendar.component(.weekday, from: today) - 1
            var delta = (target - current + 7) % 7
            if delta == 0 { delta = 7 }
            result.day = addDays(delta)
            removed.append(m.range)
        }

        // Moment seul (« le matin », « dans la soirée »…)
        if result.window == nil {
            if let m = match(#"\b(le |dans la )?(matin|matinee)\b"#) {
                result.window = .morning; removed.append(m.range)
            } else if let m = match(#"\b(l'|dans l')?apres-midi\b"#) {
                result.window = .afternoon; removed.append(m.range)
            } else if let m = match(#"\b(le |dans la )?(soir|soiree)\b"#) {
                result.window = .evening; removed.append(m.range)
            }
        }

        // Durée : « pendant 30 min », « 45 minutes », « en 1 h 30 », « 2 heures »
        if let m = match(#"\b(?:pendant|en|durant) (\d{1,2}) ?h(?:eures?)? ?(\d{1,2})?(?: ?min)?\b"#),
           let h = Int(group(m, 1) ?? "") {
            result.duration = h * 60 + (Int(group(m, 2) ?? "") ?? 0)
            removed.append(m.range)
        } else if let m = match(#"\b(?:pendant |en |durant )?(\d{1,3}) ?(?:min|mn|minutes?)\b"#),
                  let mins = Int(group(m, 1) ?? "") {
            result.duration = mins
            removed.append(m.range)
        } else if let m = match(#"\b(?:pendant |durant )?(\d{1,2}) ?heures?\b"#), let h = Int(group(m, 1) ?? "") {
            result.duration = h * 60
            removed.append(m.range)
        }

        // Heure : « à 14h », « vers 9h30 », « 14:30 », « 14h30 »
        if let m = match(#"\b(?:a|vers) (\d{1,2}) ?(?:h|:) ?(\d{2})?\b"#),
           let h = Int(group(m, 1) ?? ""), h < 24 {
            let mins = Int(group(m, 2) ?? "") ?? 0
            if mins < 60 { result.time = h * 60 + mins; removed.append(m.range) }
        } else if let m = match(#"\b(\d{1,2}) ?(?:h|:) ?(\d{2})\b"#),
                  let h = Int(group(m, 1) ?? ""), let mins = Int(group(m, 2) ?? ""), h < 24, mins < 60 {
            result.time = h * 60 + mins
            removed.append(m.range)
        }

        // Titre : la phrase sans les morceaux reconnus.
        let source = usable ? original : input
        let mutable = NSMutableString(string: source)
        for range in removed.sorted(by: { $0.location > $1.location }) where NSMaxRange(range) <= mutable.length {
            mutable.replaceCharacters(in: range, with: " ")
        }
        var title = (mutable as String)
            .components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        let trimSet = CharacterSet(charactersIn: " ,;.-–—:")
        title = title.trimmingCharacters(in: trimSet)
        // Petits mots restés seuls en fin de phrase (« acheter du lait à »).
        let dangling = [" à", " a", " le", " la", " pour", " vers", " et", " de"]
        var trimmed = true
        while trimmed {
            trimmed = false
            for word in dangling where title.lowercased().hasSuffix(word) {
                title = String(title.dropLast(word.count)).trimmingCharacters(in: trimSet)
                trimmed = true
            }
        }
        result.title = Fmt.capitalized(title)
        return result
    }
}
