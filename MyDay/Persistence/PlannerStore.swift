import Foundation
import Observation
import SwiftData

/// Source unique des données de l'app : lit et écrit les tâches et rendez-vous (SwiftData),
/// garde les réglages, et fait le lien avec le moteur de planification.
/// Les écrans n'écrivent jamais directement dans la base : ils passent par ce magasin.
@MainActor
@Observable
final class PlannerStore {
    @ObservationIgnored let context: ModelContext
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored let recommender: any Recommender

    private(set) var tasks: [PlanTask] = []
    private(set) var events: [PlanEvent] = []
    /// Heure courante, avancée chaque minute par l'app.
    private(set) var now: Date = .now
    let calendar: Calendar

    var preferences: DayPreferences {
        didSet { savePreferences() }
    }

    var firstName: String {
        didSet { defaults.set(firstName, forKey: Keys.firstName) }
    }

    private enum Keys {
        static let preferences = "myday.preferences"
        static let firstName = "myday.firstName"
    }

    init(context: ModelContext, defaults: UserDefaults = .standard, recommender: any Recommender = RuleRecommender()) {
        self.context = context
        self.defaults = defaults
        self.recommender = recommender
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Fmt.locale
        cal.firstWeekday = 2
        self.calendar = cal
        if let data = defaults.data(forKey: Keys.preferences),
           let prefs = try? JSONDecoder().decode(DayPreferences.self, from: data) {
            preferences = prefs
        } else {
            preferences = DayPreferences()
        }
        firstName = defaults.string(forKey: Keys.firstName) ?? ""
        reload()
    }

    // MARK: - Lecture

    func reload() {
        let taskFetch = FetchDescriptor<PlanTask>(predicate: #Predicate<PlanTask> { task in task.isDropped == false },
                                                  sortBy: [SortDescriptor(\.createdAt)])
        let eventFetch = FetchDescriptor<PlanEvent>(sortBy: [SortDescriptor(\.start)])
        tasks = (try? context.fetch(taskFetch)) ?? []
        events = (try? context.fetch(eventFetch)) ?? []
    }

    func tick() {
        now = .now
    }

    var today: Date { calendar.startOfDay(for: now) }

    func isSameDay(_ a: Date?, _ b: Date) -> Bool {
        guard let a else { return false }
        return calendar.isDate(a, inSameDayAs: b)
    }

    func tasks(on day: Date) -> [PlanTask] {
        tasks.filter { isSameDay($0.day, day) }
    }

    func events(on day: Date) -> [PlanEvent] {
        events.filter { calendar.isDate($0.start, inSameDayAs: day) }
    }

    func task(id: UUID) -> PlanTask? { tasks.first { $0.id == id } }

    func event(id: UUID) -> PlanEvent? { events.first { $0.id == id } }

    func request(for day: Date) -> ScheduleRequest {
        ScheduleRequest(day: day, now: now, tasks: tasks(on: day).map(\.engine), events: events(on: day).map(\.engine),
                        preferences: preferences, calendar: calendar)
    }

    func schedule(for day: Date) -> DaySchedule {
        Scheduler.plan(request(for: day))
    }

    func proposal(for day: Date, reorder: Bool = false) -> Proposal {
        let next = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day)) ?? day
        return Adjuster.propose(request(for: day), reorder: reorder, nextDay: next)
    }

    func recommendation() -> Recommendation? {
        let req = self.request(for: today)
        return recommender.recommend(schedule: Scheduler.plan(req), request: req)
    }

    /// Tâches en retard des jours passés (non faites).
    var overdueTasks: [PlanTask] {
        tasks.filter { task in
            guard !task.isDone, let day = task.day else { return false }
            return calendar.startOfDay(for: day) < today
        }
    }

    // MARK: - Écriture

    private func commit() {
        do { try context.save() } catch { print("MyDay : enregistrement impossible — \(error)") }
        reload()
    }

    /// Ajoute une tâche puis lui trouve une place (sans rien déplacer d'autre).
    func add(_ task: PlanTask) {
        context.insert(task)
        commit()
        if let day = task.day { placeNewTasks(on: day) }
    }

    /// Enregistre les modifications faites sur une tâche.
    func update(_ task: PlanTask, dayChanged: Bool) {
        if dayChanged && !task.isFixed { task.plannedStart = nil }
        commit()
        if let day = task.day { placeNewTasks(on: day) }
    }

    func delete(_ task: PlanTask) {
        context.delete(task)
        commit()
    }

    func toggleDone(_ task: PlanTask) {
        if task.isDone {
            task.isDone = false
            task.doneAt = nil
        } else {
            task.isDone = true
            task.doneAt = now
            if task.plannedStart == nil { task.plannedStart = task.startedAt ?? now }
            task.startedAt = nil
            scheduleNextOccurrence(of: task)
        }
        commit()
    }

    /// « Commencer » : la tâche passe en cours, à partir de maintenant.
    func start(_ task: PlanTask) {
        task.startedAt = now
        task.plannedStart = Scheduler.roundUp(now.addingTimeInterval(-299), minutes: Scheduler.step)
        task.day = today
        commit()
    }

    /// Reporte une tâche à un autre jour, sans heure : elle y sera placée automatiquement.
    func move(_ task: PlanTask, to day: Date) {
        task.day = calendar.startOfDay(for: day)
        if !task.isFixed { task.plannedStart = nil }
        task.startedAt = nil
        commit()
        placeNewTasks(on: day)
    }

    /// Place une tâche à une heure précise d'un jour (créneau choisi lors du bilan du soir).
    func move(_ task: PlanTask, to day: Date, at start: Date) {
        task.day = calendar.startOfDay(for: day)
        task.plannedStart = start
        task.startedAt = nil
        commit()
    }

    func drop(_ task: PlanTask) {
        task.isDropped = true
        commit()
    }

    func add(_ event: PlanEvent) {
        context.insert(event)
        commit()
    }

    func update(_ event: PlanEvent) {
        commit()
    }

    func delete(_ event: PlanEvent) {
        context.delete(event)
        commit()
    }

    /// Le rendez-vous dure plus longtemps que prévu.
    func extend(_ event: PlanEvent, minutes: Int) {
        event.end = event.end.addingTimeInterval(TimeInterval(minutes * 60))
        commit()
    }

    /// Place les tâches qui n'ont pas encore d'heure, sans toucher à celles déjà prévues
    /// (les déplacements demandent toujours l'accord de l'utilisateur, via une proposition).
    func placeNewTasks(on day: Date) {
        let result = self.proposal(for: day)
        var changed = false
        for change in result.silentChanges {
            if case .placed(let at) = change.kind, let task = self.task(id: change.taskID) {
                task.plannedStart = at
                changed = true
            }
        }
        if changed { commit() }
    }

    /// Applique une proposition acceptée. `refused` : changements refusés par l'utilisateur.
    func apply(_ proposal: Proposal, refused: Set<UUID> = []) {
        for change in proposal.changes where !refused.contains(change.taskID) {
            guard let task = self.task(id: change.taskID) else { continue }
            switch change.kind {
            case .placed(let at):
                task.plannedStart = at
            case .moved(_, let to):
                task.plannedStart = to
            case .postponed(_, let toDay):
                task.day = toDay
                task.plannedStart = nil
                task.startedAt = nil
            }
        }
        commit()
        for day in Set(proposal.changes.compactMap { change -> Date? in
            if case .postponed(_, let toDay) = change.kind { return toDay }
            return nil
        }) {
            placeNewTasks(on: day)
        }
    }

    /// Une tâche répétée faite → la suivante est créée pour sa prochaine date.
    private func scheduleNextOccurrence(of task: PlanTask) {
        guard let day = task.day,
              let next = task.recurrence.next(after: day, workdays: preferences.workdays, calendar: calendar)
        else { return }
        let copy = PlanTask(title: task.title, durationMinutes: task.durationMinutes, day: next)
        copy.notes = task.notes
        copy.priority = task.priority
        copy.window = task.window
        copy.category = task.category
        copy.recurrence = task.recurrence
        copy.isFixed = task.isFixed
        if task.isFixed, let start = task.plannedStart {
            let time = calendar.dateComponents([.hour, .minute], from: start)
            copy.plannedStart = calendar.date(bySettingHour: time.hour ?? 9, minute: time.minute ?? 0, second: 0, of: next)
        }
        context.insert(copy)
    }

    private func savePreferences() {
        if let data = try? JSONEncoder().encode(preferences) {
            defaults.set(data, forKey: Keys.preferences)
        }
    }
}
