import Foundation
import Observation

/// Calendrier Outlook publié (lien ICS) : téléchargé, lu sur l'iPhone, puis copié dans les rendez-vous de MyDay.
/// Le lien reste sur l'iPhone, dans le trousseau (Keychain) : il n'est envoyé nulle part ailleurs qu'à Outlook.
@MainActor
@Observable
final class CalendarFeed {
    var link: String {
        didSet { SecureStore.set(link.trimmingCharacters(in: .whitespacesAndNewlines), for: Keys.link) }
    }
    private(set) var lastSync: Date?
    private(set) var lastError: String?
    private(set) var eventCount = 0
    private(set) var isSyncing = false

    @ObservationIgnored private let defaults: UserDefaults

    private enum Keys {
        static let link = "myday.icsLink"
        static let lastSync = "myday.icsLastSync"
        static let count = "myday.icsCount"
    }

    /// Taille maximale acceptée pour un calendrier (au-delà, on refuse pour protéger la mémoire de l'iPhone).
    static let maxBytes = 15 * 1024 * 1024

    /// Fenêtre importée : 14 jours en arrière, 90 jours en avant.
    static let pastDays = 14
    static let futureDays = 90

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Ancienne version : le lien était dans les réglages simples. On le déplace dans le trousseau.
        if let legacy = defaults.string(forKey: Keys.link) {
            if legacy.isEmpty || SecureStore.set(legacy, for: Keys.link) { defaults.removeObject(forKey: Keys.link) }
        }
        link = SecureStore.string(for: Keys.link) ?? defaults.string(forKey: Keys.link) ?? ""
        lastSync = defaults.object(forKey: Keys.lastSync) as? Date
        eventCount = defaults.integer(forKey: Keys.count)
    }

    var isConfigured: Bool { url != nil }

    var url: URL? { Self.normalizedURL(link) }

    /// Lien utilisable : « webcal:// » devient « https:// » ; seul HTTPS est accepté (connexion chiffrée).
    nonisolated static func normalizedURL(_ raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text.lowercased().hasPrefix("webcal://") { text = "https://" + text.dropFirst("webcal://".count) }
        guard let url = URL(string: text), url.scheme?.lowercased() == "https", let host = url.host, !host.isEmpty
        else { return nil }
        return url
    }

    /// Actualise si la dernière lecture date de plus de 20 minutes.
    func syncIfNeeded(store: PlannerStore) async {
        guard isConfigured, !isSyncing else { return }
        if let lastSync, Date().timeIntervalSince(lastSync) < 20 * 60 { return }
        await sync(store: store)
    }

    func sync(store: PlannerStore) async {
        guard let url else {
            lastError = link.isEmpty ? nil : "Ce lien n'est pas valide. Il doit commencer par https:// ou webcal:// (connexion chiffrée)."
            return
        }
        isSyncing = true
        defer { isSyncing = false }
        do {
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.timeoutInterval = 30
            let session = URLSession(configuration: .ephemeral)
            defer { session.finishTasksAndInvalidate() }
            let (data, response) = try await session.data(for: request)
            guard data.count <= Self.maxBytes else {
                lastError = "Ce calendrier est trop volumineux pour être importé (plus de 15 Mo)."
                return
            }
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                lastError = "Outlook a répondu « \(http.statusCode) ». Vérifie que le calendrier est toujours publié."
                return
            }
            let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
            guard text.contains("BEGIN:VCALENDAR") else {
                lastError = "Ce lien ne renvoie pas un calendrier ICS. Copie le lien « ICS » (pas le lien « HTML »)."
                return
            }
            let now = Date()
            let from = now.addingTimeInterval(-Double(Self.pastDays) * 86_400)
            let to = now.addingTimeInterval(Double(Self.futureDays) * 86_400)
            let occurrences = await Task.detached(priority: .userInitiated) {
                ICSParser.occurrences(ICSParser.parse(text), from: from, to: to)
            }.value
            store.replaceImported(occurrences)
            eventCount = occurrences.count
            lastSync = now
            lastError = nil
            defaults.set(now, forKey: Keys.lastSync)
            defaults.set(occurrences.count, forKey: Keys.count)
        } catch {
            lastError = "Impossible de joindre Outlook. Vérifie ta connexion. MyDay garde les rendez-vous déjà importés."
        }
    }

    /// Retire le lien et les rendez-vous importés.
    func remove(store: PlannerStore) {
        link = ""
        lastSync = nil
        lastError = nil
        eventCount = 0
        defaults.removeObject(forKey: Keys.lastSync)
        defaults.removeObject(forKey: Keys.count)
        store.removeImported()
    }
}
