import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Export de toutes les données de l'utilisateur (droit d'accès et portabilité, RGPD art. 15 et 20).
/// Format JSON lisible. Le lien du calendrier Outlook n'y figure pas (c'est un secret d'accès).
struct DataExport: Codable, Equatable {
    struct Task: Codable, Equatable {
        var id: UUID
        var title: String
        var notes: String
        var durationMinutes: Int
        var priority: String
        var day: Date?
        var plannedStart: Date?
        var deadline: Date?
        var isFixed: Bool
        var isDone: Bool
        var doneAt: Date?
        var actualMinutes: Int?
        var category: String
        var recurrence: String
        var clientID: UUID?
        var focusRank: Int?
        var isDropped: Bool
        var createdAt: Date
    }

    struct Event: Codable, Equatable {
        var id: UUID
        var title: String
        var start: Date
        var end: Date
        var travelMinutes: Int
        var notes: String
        var clientID: UUID?
        var importedFromOutlook: Bool
    }

    struct Client: Codable, Equatable {
        var id: UUID
        var name: String
        var notes: String
        var followUpDays: Int
        var lastContact: Date?
        var isFavorite: Bool
        var createdAt: Date
    }

    var exportedAt: Date
    var app: String
    var firstName: String
    var preferences: DayPreferences
    var tasks: [Task]
    var events: [Event]
    var clients: [Client]

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    static func decode(_ data: Data) throws -> DataExport {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(DataExport.self, from: data)
    }
}

/// Fichier JSON proposé à l'enregistrement (app Fichiers, AirDrop…).
struct JSONExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

extension PlannerStore {
    /// Toutes les données, y compris les tâches abandonnées.
    func makeExport() -> DataExport {
        let allTasks = (try? context.fetch(FetchDescriptor<PlanTask>(sortBy: [SortDescriptor(\.createdAt)]))) ?? tasks
        let allClients = (try? context.fetch(FetchDescriptor<PlanClient>(sortBy: [SortDescriptor(\.name)]))) ?? clients
        return DataExport(
            exportedAt: now,
            app: "MyDay",
            firstName: firstName,
            preferences: preferences,
            tasks: allTasks.map {
                DataExport.Task(id: $0.id, title: $0.title, notes: $0.notes, durationMinutes: $0.durationMinutes,
                                priority: $0.priority.label, day: $0.day, plannedStart: $0.plannedStart,
                                deadline: $0.deadline, isFixed: $0.isFixed, isDone: $0.isDone, doneAt: $0.doneAt,
                                actualMinutes: $0.actualMinutes, category: $0.category.label,
                                recurrence: $0.recurrence.label, clientID: $0.clientID, focusRank: $0.focusRank,
                                isDropped: $0.isDropped, createdAt: $0.createdAt)
            },
            events: events.map {
                DataExport.Event(id: $0.id, title: $0.title, start: $0.start, end: $0.end,
                                 travelMinutes: $0.travelMinutes, notes: $0.notes, clientID: $0.clientID,
                                 importedFromOutlook: $0.isImported)
            },
            clients: allClients.map {
                DataExport.Client(id: $0.id, name: $0.name, notes: $0.notes, followUpDays: $0.followUpDays,
                                  lastContact: $0.lastContact, isFavorite: $0.isFavorite, createdAt: $0.createdAt)
            })
    }

    /// Efface toutes les données de l'app sur cet iPhone (RGPD art. 17). Irréversible.
    /// Le verrouillage Face ID est conservé (c'est une protection, pas une donnée personnelle).
    func eraseAllData() {
        try? context.delete(model: PlanTask.self)
        try? context.delete(model: PlanEvent.self)
        try? context.delete(model: PlanClient.self)
        firstName = ""
        preferences = DayPreferences()
        eraseLocalSettings()
        do {
            try context.save()
        } catch {
            Log.data.error("Effacement incomplet : \(String(describing: error), privacy: .private)")
            saveFailed = true
        }
        reload()
    }
}
