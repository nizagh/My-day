import Foundation
import Observation

/// Les onglets principaux de l'app.
enum AppTab: String, CaseIterable, Hashable {
    case balance, planning, tasks, clients, report

    var title: String {
        switch self {
        case .balance: "Solde"
        case .planning: "Planning"
        case .tasks: "Tâches"
        case .clients: "Clients"
        case .report: "Relevé"
        }
    }

    var symbol: String {
        switch self {
        case .balance: "hourglass"
        case .planning: "calendar"
        case .tasks: "checklist"
        case .clients: "scope"
        case .report: "doc.text"
        }
    }
}

/// Feuilles (sheets) ouvertes par-dessus les écrans.
enum AppSheet: Identifiable, Equatable {
    case capture(day: Date?, clientID: UUID?)
    case newTask(day: Date?, clientID: UUID?)
    case editTask(UUID)
    case newEvent(day: Date)
    case editEvent(UUID)
    case adjust(day: Date, reorder: Bool)
    case newClient
    case editClient(UUID)
    case brief
    case evening
    case settings

    var id: String {
        switch self {
        case .capture: "capture"
        case .newTask: "newTask"
        case .editTask(let id): "task-\(id)"
        case .newEvent: "newEvent"
        case .editEvent(let id): "event-\(id)"
        case .adjust(let day, let reorder): "adjust-\(day.timeIntervalSince1970)-\(reorder)"
        case .newClient: "newClient"
        case .editClient(let id): "client-\(id)"
        case .brief: "brief"
        case .evening: "evening"
        case .settings: "settings"
        }
    }
}

/// Navigation de l'app : onglet choisi, feuille ouverte, jour affiché dans Planning, client ouvert.
@MainActor
@Observable
final class AppRouter {
    var tab: AppTab = .balance
    var sheet: AppSheet?
    var planningDay: Date = Calendar.current.startOfDay(for: .now)
    /// Fiches client ouvertes dans l'onglet Clients.
    var clientPath: [UUID] = []
    /// Panneau latéral des réglages (sort du bord gauche).
    var isDrawerOpen = false

    func openDrawer() { isDrawerOpen = true }
    func closeDrawer() { isDrawerOpen = false }

    /// Ouvre une autre feuille après la fermeture de celle en cours.
    func present(_ next: AppSheet) {
        if sheet == nil {
            sheet = next
        } else {
            sheet = nil
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                self.sheet = next
            }
        }
    }

    func showPlanning(_ day: Date) {
        planningDay = day
        tab = .planning
    }

    func showClient(_ id: UUID) {
        sheet = nil
        tab = .clients
        clientPath = [id]
    }
}
