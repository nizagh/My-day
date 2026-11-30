import SwiftUI

/// Navigation principale : barre d'onglets native (Liquid Glass sous iOS 26)
/// et bouton « + » doré toujours accessible pour la saisie rapide.
struct RootView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var router = router

        TabView(selection: $router.tab) {
            Tab(AppTab.today.title, systemImage: AppTab.today.symbol, value: AppTab.today) {
                TodayView()
            }
            Tab(AppTab.planning.title, systemImage: AppTab.planning.symbol, value: AppTab.planning) {
                PlanningView()
            }
            Tab(AppTab.tasks.title, systemImage: AppTab.tasks.symbol, value: AppTab.tasks) {
                TasksView()
            }
            Tab(AppTab.myTime.title, systemImage: AppTab.myTime.symbol, value: AppTab.myTime) {
                MyTimeView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .overlay(alignment: .bottomTrailing) {
            FloatingAddButton {
                router.present(.capture(day: router.tab == .planning ? router.planningDay : nil))
            }
            .padding(.trailing, DS.Space.xl)
            .padding(.bottom, 84)
        }
        .sheet(item: $router.sheet) { sheet in
            SheetContent(sheet: sheet)
                .environment(store)
                .environment(router)
        }
        .task {
            // L'heure avance : la frise, « Et maintenant ? » et les retards suivent.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                store.tick()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.tick() }
        }
    }
}

/// Contenu de chaque feuille.
private struct SheetContent: View {
    let sheet: AppSheet
    @Environment(PlannerStore.self) private var store

    var body: some View {
        switch sheet {
        case .capture(let day):
            QuickCaptureView(defaultDay: day)
        case .newTask(let day):
            TaskEditorView(task: nil, defaultDay: day)
        case .editTask(let id):
            if let task = store.task(id: id) {
                TaskEditorView(task: task, defaultDay: nil)
            } else {
                ContentUnavailableView("Tâche introuvable", systemImage: "questionmark")
            }
        case .newEvent(let day):
            EventEditorView(event: nil, defaultDay: day)
        case .editEvent(let id):
            if let event = store.event(id: id) {
                EventEditorView(event: event, defaultDay: event.start)
            } else {
                ContentUnavailableView("Rendez-vous introuvable", systemImage: "questionmark")
            }
        case .adjust(let day, let reorder):
            AdjustView(day: day, reorder: reorder)
        case .evening:
            EveningReviewView()
        case .settings:
            SettingsView()
        }
    }
}
