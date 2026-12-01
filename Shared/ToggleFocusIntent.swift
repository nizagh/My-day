import AppIntents
import Foundation

/// Cocher (ou décocher) une des 3 priorités directement depuis le widget.
/// Le widget se met à jour tout de suite ; l'app enregistre le changement à sa prochaine ouverture.
struct ToggleFocusIntent: AppIntent {
    static let title: LocalizedStringResource = "Cocher une priorité"
    static let isDiscoverable = false

    @Parameter(title: "Tâche")
    var taskID: String

    init() {}

    init(taskID: UUID) {
        self.taskID = taskID.uuidString
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: taskID), var snapshot = SharedStore.loadSnapshot(),
              let index = snapshot.focus.firstIndex(where: { $0.id == id }) else { return .result() }
        snapshot.focus[index].isDone.toggle()
        SharedStore.save(snapshot)
        SharedStore.setPending(id, done: snapshot.focus[index].isDone)
        return .result()
    }
}
