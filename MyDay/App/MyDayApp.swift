import SwiftData
import SwiftUI

/// Point d'entrée de l'app.
@main
struct MyDayApp: App {
    private let container: ModelContainer
    @State private var store: PlannerStore
    @State private var router = AppRouter()
    @State private var feed = CalendarFeed()
    @State private var lock = AppLock()

    init() {
        let container: ModelContainer
        var storageFailed = false
        Self.protectStorage()
        do {
            container = try ModelContainer(for: PlanTask.self, PlanEvent.self, PlanClient.self)
        } catch {
            // Dernier recours : l'app reste utilisable (données non conservées) plutôt que de s'arrêter.
            Log.data.error("Base de données indisponible : \(String(describing: error), privacy: .private)")
            storageFailed = true
            container = try! ModelContainer(for: PlanTask.self, PlanEvent.self, PlanClient.self,
                                            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        }
        self.container = container
        let store = PlannerStore(context: container.mainContext)
        store.isStorageTemporary = storageFailed
        _store = State(initialValue: store)
    }

    /// Fichiers de l'app chiffrés par iOS tant que l'iPhone est verrouillé (sauf fichier déjà ouvert).
    /// Les nouveaux fichiers du dossier héritent de cette protection.
    private static func protectStorage() {
        let fm = FileManager.default
        guard let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try? fm.setAttributes([.protectionKey: FileProtectionType.completeUnlessOpen], ofItemAtPath: dir.path)
        if let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for file in files where file.lastPathComponent.hasPrefix("default.store") {
                try? fm.setAttributes([.protectionKey: FileProtectionType.completeUnlessOpen], ofItemAtPath: file.path)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(router)
                .environment(feed)
                .environment(lock)
                .tint(DS.Palette.gold)
        }
        .modelContainer(container)
    }
}
