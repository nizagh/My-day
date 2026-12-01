import Foundation
import SwiftUI
import UIKit

// Partagé entre l'app et les widgets (cible MyDayWidgets).
// L'app dépose un résumé de la journée dans le groupe d'apps ; les widgets le lisent
// et recalculent eux-mêmes le solde au fil des heures. Aucune donnée ne quitte l'iPhone.

/// Stockage partagé (groupe d'apps « group.fr.nizar.myday »).
enum SharedStore {
    static let groupID = "group.fr.nizar.myday"
    static let snapshotKey = "widget.snapshot"
    static let pendingKey = "widget.pendingToggles"

    static var defaults: UserDefaults? { UserDefaults(suiteName: groupID) }

    static func loadSnapshot() -> WidgetSnapshot? {
        guard let data = defaults?.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// Enregistre le résumé. Renvoie `true` s'il a changé (les widgets sont alors à rafraîchir).
    @discardableResult
    static func save(_ snapshot: WidgetSnapshot) -> Bool {
        guard let data = try? JSONEncoder().encode(snapshot) else { return false }
        if defaults?.data(forKey: snapshotKey) == data { return false }
        defaults?.set(data, forKey: snapshotKey)
        return true
    }

    /// Priorités cochées ou décochées depuis un widget, à appliquer par l'app : id de tâche → faite ?
    static func pendingToggles() -> [UUID: Bool] {
        let raw = defaults?.dictionary(forKey: pendingKey) as? [String: Bool] ?? [:]
        var result: [UUID: Bool] = [:]
        for (key, value) in raw { if let id = UUID(uuidString: key) { result[id] = value } }
        return result
    }

    static func setPending(_ id: UUID, done: Bool) {
        var raw = defaults?.dictionary(forKey: pendingKey) as? [String: Bool] ?? [:]
        raw[id.uuidString] = done
        defaults?.set(raw, forKey: pendingKey)
    }

    static func clearPending() {
        defaults?.removeObject(forKey: pendingKey)
    }

    /// Efface tout ce qui est partagé avec les widgets.
    static func clearAll() {
        defaults?.removeObject(forKey: snapshotKey)
        defaults?.removeObject(forKey: pendingKey)
    }
}

/// Résumé de la journée pour les widgets.
struct WidgetSnapshot: Codable, Equatable, Sendable {
    struct Block: Codable, Equatable, Sendable {
        var title: String
        var start: Date
        var end: Date
        var isEvent: Bool
        var isDone: Bool
        var travelMinutes: Int
        var clientName: String?
        var colorIndex: Int?
    }

    struct Slot: Codable, Equatable, Sendable {
        var start: Date
        var end: Date
    }

    struct Focus: Codable, Equatable, Identifiable, Sendable {
        var id: UUID
        var rank: Int
        var title: String
        var isDone: Bool
        var clientName: String?
        var colorIndex: Int?
        /// « Leroy · 16:30 · 1 h »
        var meta: String
    }

    /// Temps promis à un client (pour la phrase « dont 1 h 15 pour Leroy »).
    struct ClientShare: Equatable, Sendable {
        var name: String
        var colorIndex: Int
        var minutes: Int
    }

    var dayStart: Date
    var dayEnd: Date
    var blocks: [Block]
    var freeSlots: [Slot]
    var unplacedMinutes: Int
    var focus: [Focus]
    var followUps: Int
    /// Verrouillage Face ID actif dans l'app : les widgets masquent titres et noms de clients.
    var hideDetails: Bool?

    // MARK: - Calculs à une heure donnée (le widget avance dans la journée sans l'app)

    func isSameDay(_ date: Date) -> Bool {
        Calendar.current.isDate(date, inSameDayAs: dayStart)
    }

    var totalMinutes: Int { max(0, Int(dayEnd.timeIntervalSince(dayStart) / 60)) }

    func freeMinutes(at date: Date) -> Int {
        freeSlots.reduce(0) { sum, slot in
            let start = max(slot.start, date)
            return sum + max(0, Int(slot.end.timeIntervalSince(start) / 60))
        }
    }

    /// Solde : temps libre restant moins ce qui n'a pas de place. Négatif = à découvert.
    func balance(at date: Date) -> Int { freeMinutes(at: date) - unplacedMinutes }

    func spentMinutes(at date: Date) -> Int {
        max(0, min(totalMinutes, Int(min(date, dayEnd).timeIntervalSince(dayStart) / 60)))
    }

    /// Temps encore réservé par client, du plus grand au plus petit.
    func clientShares(at date: Date) -> [ClientShare] {
        var byName: [String: ClientShare] = [:]
        for block in blocks where !block.isDone && block.end > date {
            guard let name = block.clientName, let color = block.colorIndex else { continue }
            let minutes = max(0, Int(block.end.timeIntervalSince(max(block.start, date)) / 60))
            byName[name, default: ClientShare(name: name, colorIndex: color, minutes: 0)].minutes += minutes
        }
        return byName.values.filter { $0.minutes > 0 }.sorted { $0.minutes > $1.minutes }
    }

    func reservedMinutes(at date: Date) -> Int {
        max(0, totalMinutes - spentMinutes(at: date) - freeMinutes(at: date))
    }

    /// La chose en cours ou la prochaine.
    func next(at date: Date) -> Block? {
        blocks.filter { !$0.isDone && $0.end > date }.min { $0.start < $1.start }
    }
}

/// Couleurs partagées (mêmes valeurs que `DS.Palette` de l'app).
enum WidgetPalette {
    static let clientHex: [UInt32] = [0xA99AE0, 0x7FD1A8, 0xE7A27C, 0x8FB8FF, 0xE9C27A, 0xE58FB0, 0x6CCFD0, 0x9AA5B8]

    static func client(_ index: Int?) -> Color {
        guard let index else { return text }
        let i = ((index % clientHex.count) + clientHex.count) % clientHex.count
        return Color(widgetHex: clientHex[i])
    }

    static let background = Color(widgetLight: 0xFFFFFF, dark: 0x0A0B0B)
    static let text = Color(widgetLight: 0x141515, dark: 0xF1F0EC)
    static let secondary = Color(widgetLight: 0x5C5F66, dark: 0xF1F0EC, darkAlpha: 0.6)
    static let tertiary = Color(widgetLight: 0x8D9096, dark: 0xF1F0EC, darkAlpha: 0.4)
    static let track = Color(widgetLight: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.16)
    static let gold = Color(widgetHex: 0xD49A45)
    static let goldText = Color(widgetLight: 0x9A6224, dark: 0xE9C27A)
    static let negative = Color(widgetLight: 0xD2473A, dark: 0xFF8A7A)
    static let onGold = Color(widgetHex: 0x1A1209)
}

extension Color {
    init(widgetHex hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }

    init(widgetLight light: UInt32, dark: UInt32, lightAlpha: Double = 1, darkAlpha: Double = 1) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            let alpha = traits.userInterfaceStyle == .dark ? darkAlpha : lightAlpha
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: CGFloat(alpha))
        })
    }
}

extension View {
    /// Titres et noms de clients : masqués sur l'écran verrouillé (réglage iOS « données sensibles »),
    /// et toujours masqués si le verrouillage Face ID de l'app est actif.
    func widgetSensitive(_ hide: Bool) -> some View {
        privacySensitive().redacted(reason: hide ? .privacy : [])
    }
}
