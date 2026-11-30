import SwiftUI

/// Les onglets principaux de l'app (voir docs/ARCHITECTURE.md).
enum AppTab: String, CaseIterable, Hashable {
    case today, planning, tasks, myTime

    var title: String {
        switch self {
        case .today: "Aujourd'hui"
        case .planning: "Planning"
        case .tasks: "Tâches"
        case .myTime: "Mon temps"
        }
    }

    var symbol: String {
        switch self {
        case .today: "sun.max"
        case .planning: "calendar"
        case .tasks: "list.bullet"
        case .myTime: "chart.bar"
        }
    }
}

/// Navigation principale : barre d'onglets native (Liquid Glass sous iOS 26).
/// Phase 1 : chaque onglet est vide et le dit clairement ; les écrans arrivent en phase 2.
struct RootView: View {
    @State private var tab: AppTab = .today

    var body: some View {
        TabView(selection: $tab) {
            ForEach(AppTab.allCases, id: \.self) { item in
                Tab(item.title, systemImage: item.symbol, value: item) {
                    NavigationStack {
                        ContentUnavailableView(
                            item.title,
                            systemImage: item.symbol,
                            description: Text("Écran en cours de construction.")
                        )
                        .navigationTitle(item.title)
                    }
                }
            }
        }
    }
}

#Preview {
    RootView()
}
