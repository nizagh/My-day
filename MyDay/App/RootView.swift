import SwiftUI

/// Navigation principale : barre d'onglets native (Liquid Glass sous iOS 26), bouton « + » toujours accessible,
/// verrouillage Face ID par-dessus tout.
struct RootView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(CalendarFeed.self) private var feed
    @Environment(AppLock.self) private var lock
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var router = router

        TabView(selection: $router.tab) {
            Tab(AppTab.balance.title, systemImage: AppTab.balance.symbol, value: AppTab.balance) {
                BalanceView()
            }
            Tab(AppTab.planning.title, systemImage: AppTab.planning.symbol, value: AppTab.planning) {
                PlanningView()
            }
            Tab(AppTab.tasks.title, systemImage: AppTab.tasks.symbol, value: AppTab.tasks) {
                TasksView()
            }
            Tab(AppTab.clients.title, systemImage: AppTab.clients.symbol, value: AppTab.clients) {
                ClientsView()
            }
            Tab(AppTab.report.title, systemImage: AppTab.report.symbol, value: AppTab.report) {
                ReportView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .overlay(alignment: .bottomTrailing) {
            if router.tab != .clients || router.clientPath.isEmpty {
                FloatingAddButton {
                    router.present(.capture(day: router.tab == .planning ? router.planningDay : nil, clientID: nil))
                }
                .padding(.trailing, DS.Space.xl)
                .padding(.bottom, 84)
            }
        }
        .sheet(item: $router.sheet) { sheet in
            SheetContent(sheet: sheet)
                .environment(store)
                .environment(router)
                .environment(feed)
                .environment(lock)
        }
        .overlay {
            if lock.isEnabled && (lock.isLocked || (lock.hidePreview && scenePhase != .active)) {
                LockScreenView(showsButton: lock.isLocked)
                    .transition(.opacity)
            }
        }
        .animation(DS.Motion.quick, value: lock.isLocked)
        .task {
            if lock.isLocked { await lock.unlock() }
            await feed.syncIfNeeded(store: store)
            // L'heure avance : le solde, « Maintenant » et les retards suivent.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                store.tick()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                lock.didEnterBackground()
            case .active:
                store.tick()
                lock.didBecomeActive()
                Task {
                    if lock.isLocked { await lock.unlock() }
                    await feed.syncIfNeeded(store: store)
                }
            default:
                break
            }
        }
    }
}

/// Contenu de chaque feuille.
private struct SheetContent: View {
    let sheet: AppSheet
    @Environment(PlannerStore.self) private var store

    var body: some View {
        switch sheet {
        case .capture(let day, let clientID):
            QuickCaptureView(defaultDay: day, defaultClient: clientID)
        case .newTask(let day, let clientID):
            TaskEditorView(task: nil, defaultDay: day, defaultClient: clientID)
        case .editTask(let id):
            if let task = store.task(id: id) {
                TaskEditorView(task: task, defaultDay: nil, defaultClient: nil)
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
        case .newClient:
            ClientEditorView(client: nil)
        case .editClient(let id):
            if let client = store.client(id: id) {
                ClientEditorView(client: client)
            } else {
                ContentUnavailableView("Client introuvable", systemImage: "questionmark")
            }
        case .brief:
            BriefView()
        case .evening:
            EveningReviewView()
        case .settings:
            SettingsView()
        }
    }
}
