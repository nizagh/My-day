import OSLog

/// Journal de l'app (Console d'Apple). Les détails d'erreur sont marqués privés : ils n'apparaissent pas
/// dans les journaux partagés ou envoyés à Apple, seulement sur un Mac de développement relié à l'iPhone.
enum Log {
    static let data = Logger(subsystem: "fr.nizar.myday", category: "donnees")
}
