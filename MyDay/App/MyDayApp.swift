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
        do {
            container = try ModelContainer(for: PlanTask.self, PlanEvent.self, PlanClient.self)
        } catch {
            // Dernier recours : l'app reste utilisable (données non conservées) plutôt que de s'arrêter.
            print("MyDay : base de données indisponible — \(error)")
            container = try! ModelContainer(for: PlanTask.self, PlanEvent.self, PlanClient.self,
                                            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        }
        self.container = container
        _store = State(initialValue: PlannerStore(context: container.mainContext))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(router)
                .environment(feed)
                .environment(lock)
                .tint(DS.Palette.positive)
        }
        .modelContainer(container)
    }
}
