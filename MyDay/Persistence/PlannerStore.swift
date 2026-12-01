import Foundation
import Observation
import SwiftData
import SwiftUI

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
    private(set) var clients: [PlanClient] = []
    /// La base de données n'a pas pu s'ouvrir : l'app fonctionne, mais rien n'est conservé.
    var isStorageTemporary = false
    /// Le dernier enregistrement a échoué (affiché à l'utilisateur).
    var saveFailed = false
    /// Augmente à chaque modification des données (sert à rafraîchir les widgets).
    private(set) var revision = 0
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
        static let importedExtensions = "myday.icsExtensions"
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
        revision += 1
        let taskFetch = FetchDescriptor<PlanTask>(predicate: #Predicate<PlanTask> { task in task.isDropped == false },
                                                  sortBy: [SortDescriptor(\.createdAt)])
        let eventFetch = FetchDescriptor<PlanEvent>(sortBy: [SortDescriptor(\.start)])
        tasks = (try? context.fetch(taskFetch)) ?? []
        events = (try? context.fetch(eventFetch)) ?? []
        let clientFetch = FetchDescriptor<PlanClient>(predicate: #Predicate<PlanClient> { c in c.isArchived == false },
                                                      sortBy: [SortDescriptor(\.name)])
        clients = (try? context.fetch(clientFetch)) ?? []
    }

    func tick() {
        now = .now
    }

    var today: Date { calendar.startOfDay(for: now) }

    /// Fin de la journée réglée, aujourd'hui.
    var dayEndToday: Date { today.addingTimeInterval(TimeInterval(preferences.dayEnd * 60)) }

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
        do {
            try context.save()
        } catch {
            Log.data.error("Enregistrement impossible : \(String(describing: error), privacy: .private)")
            saveFailed = true
        }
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
            if let started = task.startedAt {
                task.actualMinutes = max(1, Int(now.timeIntervalSince(started) / 60))
            }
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
    /// Pour un rendez-vous Outlook, la prolongation est gardée sur l'iPhone et réappliquée à chaque actualisation.
    func extend(_ event: PlanEvent, minutes: Int) {
        event.end = event.end.addingTimeInterval(TimeInterval(minutes * 60))
        event.extendedMinutes += minutes
        if event.isImported {
            var extensions = defaults.dictionary(forKey: Keys.importedExtensions) as? [String: Int] ?? [:]
            extensions[event.externalID, default: 0] += minutes
            defaults.set(extensions, forKey: Keys.importedExtensions)
        }
        commit()
    }

    // MARK: - Calendrier Outlook (lien ICS)

    /// Remplace les rendez-vous importés par ceux du calendrier, en gardant les prolongations faites sur l'iPhone.
    func replaceImported(_ occurrences: [ICSOccurrence]) {
        for event in events where event.isImported { context.delete(event) }
        let extensions = defaults.dictionary(forKey: Keys.importedExtensions) as? [String: Int] ?? [:]
        for occ in occurrences {
            let event = PlanEvent(title: occ.title, start: occ.start, end: occ.end)
            event.source = "ics"
            event.externalID = occ.id
            if let extra = extensions[occ.id] {
                event.end = occ.end.addingTimeInterval(TimeInterval(extra * 60))
                event.extendedMinutes = extra
            }
            event.clientID = clientMatching(occ.title)?.id
            context.insert(event)
        }
        // Les prolongations des rendez-vous disparus ne servent plus.
        let ids = Set(occurrences.map(\.id))
        defaults.set(extensions.filter { ids.contains($0.key) }, forKey: Keys.importedExtensions)
        commit()
    }

    func removeImported() {
        for event in events where event.isImported { context.delete(event) }
        defaults.removeObject(forKey: Keys.importedExtensions)
        commit()
    }

    // MARK: - Clients

    func client(id: UUID?) -> PlanClient? {
        guard let id else { return nil }
        return clients.first { $0.id == id }
    }

    /// Client dont le nom apparaît dans un titre (rendez-vous Outlook, par exemple).
    func clientMatching(_ title: String) -> PlanClient? {
        clients.filter { !$0.name.isEmpty && title.localizedCaseInsensitiveContains($0.name) }
            .max { $0.name.count < $1.name.count }
    }

    func client(for task: PlanTask) -> PlanClient? { client(id: task.clientID) }

    func client(for event: PlanEvent) -> PlanClient? { client(id: event.clientID) ?? clientMatching(event.title) }

    func color(of client: PlanClient?) -> Color? {
        client.map { DS.Palette.client($0.colorIndex) }
    }

    func addClient(_ client: PlanClient) {
        context.insert(client)
        commit()
        relinkImportedEvents()
    }

    func updateClient(_ client: PlanClient) {
        commit()
        relinkImportedEvents()
    }

    /// Retire un client : ses tâches restent, sans client.
    func deleteClient(_ client: PlanClient) {
        for task in tasks where task.clientID == client.id { task.clientID = nil }
        for event in events where event.clientID == client.id { event.clientID = nil }
        context.delete(client)
        commit()
    }

    func markContact(_ client: PlanClient) {
        client.lastContact = now
        commit()
    }

    func toggleFavorite(_ client: PlanClient) {
        client.isFavorite.toggle()
        commit()
    }

    /// Prochaine couleur libre de la palette.
    var nextClientColor: Int {
        let used = Set(clients.map(\.colorIndex))
        return (0..<DS.Palette.clients.count).first { !used.contains($0) } ?? clients.count % DS.Palette.clients.count
    }

    private func relinkImportedEvents() {
        for event in events where event.isImported { event.clientID = clientMatching(event.title)?.id }
        commit()
    }

    func openTasks(of client: PlanClient) -> [PlanTask] {
        tasks.filter { $0.clientID == client.id && !$0.isDone }
    }

    func upcomingEvents(of client: PlanClient) -> [PlanEvent] {
        events.filter { $0.end > now && self.client(for: $0)?.id == client.id }
    }

    func attentionInput(for client: PlanClient) -> ClientAttentionInput {
        let open = openTasks(of: client)
        let days = client.lastContact.map {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: $0), to: today).day ?? 0
        }
        let overdue = open.filter { task in
            if let deadline = task.deadline, deadline < now { return true }
            if let day = task.day, calendar.startOfDay(for: day) < today { return true }
            return false
        }
        let dueToday = open.filter { task in
            isSameDay(task.day, today) || task.deadline.map { calendar.isDate($0, inSameDayAs: today) } == true
        }
        let eventsToday = events.filter { calendar.isDate($0.start, inSameDayAs: today) && self.client(for: $0)?.id == client.id }
        return ClientAttentionInput(daysSinceContact: days, followUpDays: client.followUpDays,
                                    overdueTasks: overdue.count, dueTodayTasks: dueToday.count,
                                    eventsToday: eventsToday.count, openTasks: open.count)
    }

    func daysSinceContact(_ client: PlanClient) -> Int? { attentionInput(for: client).daysSinceContact }

    var clientsToFollowUp: [PlanClient] {
        clients.filter { ClientAttention.needsFollowUp(attentionInput(for: $0)) }
    }

    // MARK: - Priorités du jour

    /// Les 3 priorités du jour, dans l'ordre.
    func focusTasks(on day: Date) -> [PlanTask] {
        tasks.filter { task in
            guard task.focusRank != nil, let focusDay = task.focusDay else { return false }
            return calendar.isDate(focusDay, inSameDayAs: day)
        }
        .sorted { ($0.focusRank ?? 9) < ($1.focusRank ?? 9) }
    }

    /// Ajoute une tâche aux priorités du jour (3 au plus). La tâche est prévue aujourd'hui.
    @discardableResult
    func addToFocus(_ task: PlanTask) -> Bool {
        let current = focusTasks(on: today).filter { $0.id != task.id }
        guard current.count < 3 else { return false }
        task.focusRank = current.count + 1
        task.focusDay = today
        if !isSameDay(task.day, today) {
            task.day = today
            if !task.isFixed { task.plannedStart = nil }
        }
        commit()
        placeNewTasks(on: today)
        return true
    }

    func removeFromFocus(_ task: PlanTask) {
        let day = task.focusDay ?? today
        task.focusRank = nil
        task.focusDay = nil
        for (index, other) in focusTasks(on: day).filter({ $0.id != task.id }).enumerated() {
            other.focusRank = index + 1
        }
        commit()
    }

    func isFocus(_ task: PlanTask) -> Bool {
        task.focusRank != nil && isSameDay(task.focusDay, today)
    }

    // MARK: - Solde du jour

    func budget(for day: Date) -> DayBudget {
        let req = self.request(for: day)
        let schedule = Scheduler.plan(req)
        return BudgetCalculator.budget(schedule: schedule, request: req) { block in
            switch block.kind {
            case .task: return self.task(id: block.id)?.clientID
            case .event: return self.event(id: block.id).flatMap { self.client(for: $0)?.id }
            }
        }
    }

    // MARK: - Relevé (temps prévu / passé)

    /// Éléments de temps d'une période : tâches (durée estimée / temps réel) et rendez-vous (durée).
    func timeEntries(from start: Date, to end: Date) -> [TimeEntry] {
        var entries: [TimeEntry] = []
        for task in tasks {
            guard let day = task.day, day >= calendar.startOfDay(for: start), day < end else { continue }
            let actual: Int? = task.isDone ? (task.actualMinutes ?? task.durationMinutes) : nil
            entries.append(TimeEntry(group: task.clientID, planned: task.durationMinutes, actual: actual))
        }
        for event in events where event.start >= start && event.start < end {
            let minutes = max(0, Int(event.end.timeIntervalSince(event.start) / 60))
            entries.append(TimeEntry(group: client(for: event)?.id, planned: max(0, minutes - event.extendedMinutes),
                                     actual: event.end <= now ? minutes : nil))
        }
        return entries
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
        // Déjà créée (tâche cochée, décochée puis recochée) : pas de doublon.
        let exists = tasks.contains { other in
            other.id != task.id && !other.isDropped && other.title == task.title
                && other.recurrenceRaw == task.recurrenceRaw && isSameDay(other.day, next)
        }
        if exists { return }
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

    /// Efface les réglages locaux liés aux données (prénom, journée type, prolongations Outlook).
    func eraseLocalSettings() {
        for key in [Keys.preferences, Keys.firstName, Keys.importedExtensions] {
            defaults.removeObject(forKey: key)
        }
    }

    private func savePreferences() {
        if let data = try? JSONEncoder().encode(preferences) {
            defaults.set(data, forKey: Keys.preferences)
        }
    }
}
