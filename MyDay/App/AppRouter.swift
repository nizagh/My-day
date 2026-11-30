import Foundation
import Observation

/// Les onglets principaux de l'app.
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
        case .today: "house"
        case .planning: "calendar"
        case .tasks: "checklist"
        case .myTime: "chart.bar"
        }
    }
}

/// Feuilles (sheets) ouvertes par-dessus les écrans.
enum AppSheet: Identifiable, Equatable {
    case capture(day: Date?)
    case newTask(day: Date?)
    case editTask(UUID)
    case newEvent(day: Date)
    case editEvent(UUID)
    case adjust(day: Date, reorder: Bool)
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
        case .evening: "evening"
        case .settings: "settings"
        }
    }
}

/// Navigation de l'app : onglet choisi, feuille ouverte, jour affiché dans Planning.
@MainActor
@Observable
final class AppRouter {
    var tab: AppTab = .today
    var sheet: AppSheet?
    var planningDay: Date = Calendar.current.startOfDay(for: .now)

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
}
