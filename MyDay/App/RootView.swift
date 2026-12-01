import SwiftUI

/// Navigation principale :
/// - les 5 pages défilent d'un simple glissement à gauche ou à droite (la page suit le doigt) ;
/// - barre d'onglets en verre (Liquid Glass) en bas, bouton « + » doré toujours accessible ;
/// - réglages dans un panneau qui sort du bord gauche (tirer depuis le bord), fermé par un toucher
///   ou un glissement en dehors ;
/// - verrouillage Face ID par-dessus tout.
struct RootView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(CalendarFeed.self) private var feed
    @Environment(AppLock.self) private var lock
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Page affichée par le défilement (synchronisée avec `router.tab`).
    @State private var page: AppTab? = .balance
    /// Ouverture du panneau pendant un glissement (0 = fermé, 1 = ouvert), `nil` hors glissement.
    @State private var drawerDrag: CGFloat?

    var body: some View {
        @Bindable var router = router

        GeometryReader { geo in
            let drawerWidth = min(geo.size.width * 0.86, 380)
            let fraction = drawerFraction
            let inClientDetail = router.tab == .clients && !router.clientPath.isEmpty

            ZStack(alignment: .leading) {
                pager(inClientDetail: inClientDetail)
                    .overlay(alignment: .bottom) {
                        if !inClientDetail {
                            GlassTabBar(selection: $router.tab)
                                .padding(.horizontal, DS.Space.l)
                                .padding(.bottom, 6)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if !inClientDetail {
                            FloatingAddButton {
                                router.present(.capture(day: router.tab == .planning ? router.planningDay : nil, clientID: nil))
                            }
                            .padding(.trailing, DS.Space.xl)
                            .padding(.bottom, 90)
                        }
                    }
                    // Bord gauche : tirer pour sortir le panneau des réglages.
                    .overlay(alignment: .leading) {
                        if !inClientDetail && !router.isDrawerOpen {
                            Color.clear
                                .frame(width: 22)
                                .contentShape(Rectangle())
                                .gesture(edgeDrag(width: drawerWidth))
                                .accessibilityHidden(true)
                        }
                    }

                // Voile : un toucher ou un glissement le ferme.
                if fraction > 0 {
                    Color.black.opacity(0.45 * fraction)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture { setDrawer(open: false) }
                        .gesture(closeDrag(width: drawerWidth))
                        .accessibilityLabel("Fermer les réglages")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { setDrawer(open: false) }
                }

                if fraction > 0 {
                    SettingsView(onClose: { setDrawer(open: false) })
                        .frame(width: drawerWidth)
                        .frame(maxHeight: .infinity)
                        .background(DS.Palette.sheet)
                        .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: 28, topTrailingRadius: 28, style: .continuous))
                        .shadow(color: .black.opacity(0.35 * fraction), radius: 24, x: 6)
                        .ignoresSafeArea(.container, edges: .vertical)
                        .offset(x: -drawerWidth * (1 - fraction))
                        .simultaneousGesture(closeDrag(width: drawerWidth))
                        .accessibilityAddTraits(.isModal)
                        .accessibilityAction(.escape) { setDrawer(open: false) }
                        .transition(.identity)
                }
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
        .onChange(of: page) { _, new in
            if let new, new != router.tab { router.tab = new }
        }
        .onChange(of: router.tab) { _, new in
            if page != new {
                if reduceMotion { page = new } else { withAnimation(DS.Motion.spring) { page = new } }
            }
        }
        .onChange(of: lock.isEnabled) { _, _ in
            WidgetPublisher.publish(store: store, hideDetails: lock.isEnabled)
        }
        .alert("Enregistrement impossible", isPresented: Binding(
            get: { store.isStorageTemporary || store.saveFailed },
            set: { if !$0 { store.isStorageTemporary = false; store.saveFailed = false } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.isStorageTemporary
                 ? "La base de données de MyDay n'a pas pu s'ouvrir. Tu peux utiliser l'app, mais rien ne sera conservé après sa fermeture. Redémarre l'iPhone ; si le problème continue, écris au support."
                 : "Ta dernière modification n'a pas pu être enregistrée. Réessaie dans un instant.")
        }
        .onChange(of: store.revision) { _, _ in
            WidgetPublisher.publish(store: store, hideDetails: lock.isEnabled)
        }
        .task {
            page = router.tab
            WidgetPublisher.applyPendingToggles(store: store)
            WidgetPublisher.publish(store: store, hideDetails: lock.isEnabled)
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
                WidgetPublisher.publish(store: store, hideDetails: lock.isEnabled)
            case .active:
                store.tick()
                WidgetPublisher.applyPendingToggles(store: store)
                WidgetPublisher.publish(store: store, hideDetails: lock.isEnabled)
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

    // MARK: - Pages

    private func pager(inClientDetail: Bool) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(AppTab.allCases, id: \.self) { tab in
                    pageContent(tab)
                        .containerRelativeFrame(.horizontal)
                        .id(tab)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $page)
        // Dans une fiche client, le glissement depuis le bord sert au retour.
        .scrollDisabled(inClientDetail || router.isDrawerOpen)
    }

    @ViewBuilder
    private func pageContent(_ tab: AppTab) -> some View {
        switch tab {
        case .balance: BalanceView()
        case .planning: PlanningView()
        case .tasks: TasksView()
        case .clients: ClientsView()
        case .report: ReportView()
        }
    }

    // MARK: - Panneau latéral

    private var drawerFraction: CGFloat {
        if let drawerDrag { return min(1, max(0, drawerDrag)) }
        return router.isDrawerOpen ? 1 : 0
    }

    private func setDrawer(open: Bool) {
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : DS.Motion.spring) {
            router.isDrawerOpen = open
            drawerDrag = nil
        }
    }

    /// Tirer depuis le bord gauche : le panneau suit le doigt.
    private func edgeDrag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { value in
                drawerDrag = max(0, value.translation.width) / width
            }
            .onEnded { value in
                let open = value.translation.width > width * 0.33 || value.predictedEndTranslation.width > width * 0.6
                setDrawer(open: open)
            }
    }

    /// Glisser vers la gauche (sur le panneau ou à côté) : le panneau se referme.
    private func closeDrag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 14, coordinateSpace: .global)
            .onChanged { value in
                guard router.isDrawerOpen, abs(value.translation.width) > abs(value.translation.height) else { return }
                drawerDrag = 1 + min(0, value.translation.width) / width
            }
            .onEnded { value in
                guard router.isDrawerOpen, drawerDrag != nil else { return }
                let close = value.translation.width < -width * 0.25 || value.predictedEndTranslation.width < -width * 0.5
                setDrawer(open: !close)
            }
    }
}

/// Barre d'onglets en verre (Liquid Glass d'iOS 26) : icône + nom, l'onglet choisi en pastille.
struct GlassTabBar: View {
    @Binding var selection: AppTab
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                let selected = tab == selection
                Button {
                    withAnimation(DS.Motion.spring) { selection = tab }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 19, weight: selected ? .semibold : .regular))
                        Text(tab.title)
                            .font(.system(size: 10, weight: selected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(selected ? DS.Palette.text : DS.Palette.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background {
                        if selected {
                            Capsule().fill(DS.Palette.fill)
                                .matchedGeometryEffect(id: "pill", in: pill)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(5)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Onglets")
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
