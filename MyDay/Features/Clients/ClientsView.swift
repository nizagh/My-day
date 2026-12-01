import SwiftUI

/// Onglet Clients : radar (qui demande ton attention aujourd'hui), puis la liste du portefeuille.
struct ClientsView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @State private var search = ""
    @State private var filter = Filter.all

    enum Filter: String, CaseIterable {
        case all = "Tous", followUp = "À relancer", favorites = "Favoris"
    }

    var body: some View {
        @Bindable var router = router
        let scored = store.clients.map { (client: $0, input: store.attentionInput(for: $0)) }
            .map { RadarClient(client: $0.client, score: ClientAttention.score($0.input),
                               followUp: ClientAttention.needsFollowUp($0.input), input: $0.input) }

        NavigationStack(path: $router.clientPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xl) {
                    HStack(alignment: .bottom) {
                        ScreenTitle(title: "Tes clients", subtitle: Fmt.capitalized(Fmt.longDay(store.now)))
                        Spacer()
                        Button("+ Client") { router.present(.newClient) }
                            .buttonStyle(PillButtonStyle(prominent: true))
                    }

                    if store.clients.isEmpty {
                        emptyState
                    } else {
                        ClientRadar(items: scored) { router.clientPath.append($0.id) }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, DS.Space.s)

                        Text("Plus un client est proche du centre, plus il demande ton attention aujourd'hui.")
                            .font(.dsCaption)
                            .foregroundStyle(DS.Palette.textSecondary)

                        todaySection(scored)
                        allSection(scored)
                    }
                }
                .padding(.horizontal, DS.Space.screen)
                .padding(.top, DS.Space.s)
                .padding(.bottom, 140)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(ScreenBackground(glow: DS.Palette.sky))
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                ClientDetailView(clientID: id)
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("Ton portefeuille est vide").font(.dsTitleSmall)
            Text("Ajoute tes clients : MyDay rattache leurs tâches et leurs rendez-vous Outlook (quand leur nom est dans le titre), et te dit qui relancer.")
                .font(.dsCallout)
                .foregroundStyle(DS.Palette.textSecondary)
            Button("Ajouter un client") { router.present(.newClient) }
                .buttonStyle(PrimaryButtonStyle(height: 46))
                .padding(.top, DS.Space.s)
        }
        .dsCard()
    }

    @ViewBuilder
    private func todaySection(_ items: [RadarClient]) -> some View {
        let attention = items.filter { $0.score >= 0.5 }.sorted { $0.score > $1.score }
        if !attention.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                SectionLabel(text: "Aujourd'hui")
                VStack(spacing: 0) {
                    ForEach(attention) { item in
                        Button { router.clientPath.append(item.client.id) } label: {
                            HStack(spacing: DS.Space.m) {
                                Circle().fill(DS.Palette.client(item.client.colorIndex)).frame(width: 10, height: 10)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.client.name).font(.system(.body, weight: .medium))
                                    Text(summary(item)).font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
                                }
                                Spacer()
                                if item.score >= ClientAttention.urgentThreshold {
                                    Text("urgent").font(.system(.caption, weight: .semibold)).foregroundStyle(DS.Palette.negative)
                                } else if let minutes = todayMinutes(item.client), minutes > 0 {
                                    Text(Fmt.duration(minutes)).font(.dsCaption.monospacedDigit())
                                        .foregroundStyle(DS.Palette.textSecondary)
                                }
                            }
                            .padding(.vertical, DS.Space.m)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if item.id != attention.last?.id { Divider().overlay(DS.Palette.hairline) }
                    }
                }
                .padding(.horizontal, DS.Space.l)
                .dsCard(padding: 0)
            }
        }
    }

    @ViewBuilder
    private func allSection(_ items: [RadarClient]) -> some View {
        let shown = items.filter { item in
            let matches = search.isEmpty || item.client.name.localizedCaseInsensitiveContains(search)
            switch filter {
            case .all: return matches
            case .followUp: return matches && item.followUp
            case .favorites: return matches && item.client.isFavorite
            }
        }
        VStack(alignment: .leading, spacing: DS.Space.m) {
            SectionLabel(text: "Portefeuille", trailing: "\(store.clients.count) clients")
            HStack(spacing: DS.Space.s) {
                Image(systemName: "magnifyingglass").foregroundStyle(DS.Palette.textTertiary)
                TextField("Rechercher", text: $search)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, DS.Space.m)
            .frame(minHeight: 40)
            .background(Capsule().fill(DS.Palette.fill))

            HStack(spacing: DS.Space.s) {
                ForEach(Filter.allCases, id: \.self) { item in
                    let count = item == .followUp ? items.filter(\.followUp).count : nil
                    Button {
                        withAnimation(DS.Motion.quick) { filter = item }
                    } label: {
                        Text(count.map { "\(item.rawValue) · \($0)" } ?? item.rawValue)
                    }
                    .buttonStyle(PillButtonStyle(prominent: filter == item, height: 32))
                }
            }

            VStack(spacing: 0) {
                ForEach(shown) { item in
                    Button { router.clientPath.append(item.client.id) } label: {
                        HStack(spacing: DS.Space.m) {
                            ClientAvatar(initials: item.client.initials, color: DS.Palette.client(item.client.colorIndex))
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 4) {
                                    Text(item.client.name).font(.system(.body, weight: .medium))
                                    if item.client.isFavorite {
                                        Image(systemName: "star.fill").font(.caption2).foregroundStyle(DS.Palette.sand)
                                    }
                                }
                                Text(listSummary(item)).font(.dsMicro).foregroundStyle(DS.Palette.textSecondary)
                            }
                            Spacer()
                            if item.followUp {
                                Text("à relancer").font(.system(.caption, weight: .semibold)).foregroundStyle(DS.Palette.negative)
                            } else {
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(DS.Palette.textTertiary)
                            }
                        }
                        .padding(.vertical, DS.Space.m)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if item.id != shown.last?.id { Divider().overlay(DS.Palette.hairline).padding(.leading, 52) }
                }
                if shown.isEmpty {
                    Text("Aucun client ici.").font(.dsCallout).foregroundStyle(DS.Palette.textSecondary)
                        .padding(.vertical, DS.Space.l)
                }
            }
            .padding(.horizontal, DS.Space.l)
            .dsCard(padding: 0)
        }
    }

    private func todayMinutes(_ client: PlanClient) -> Int? {
        store.budget(for: store.today).reservedByGroup[client.id]
    }

    private func summary(_ item: RadarClient) -> String {
        var parts: [String] = []
        if item.followUp, let days = item.input.daysSinceContact { parts.append("à relancer (\(days) j)") }
        if item.input.overdueTasks > 0 { parts.append(item.input.overdueTasks == 1 ? "1 tâche en retard" : "\(item.input.overdueTasks) tâches en retard") }
        if item.input.eventsToday > 0, let event = store.upcomingEvents(of: item.client).first(where: {
            store.calendar.isDate($0.start, inSameDayAs: store.today)
        }) {
            parts.append("\(event.title) à \(Fmt.time(event.start))")
        }
        if item.input.dueTodayTasks > 0 { parts.append(item.input.dueTodayTasks == 1 ? "1 tâche aujourd'hui" : "\(item.input.dueTodayTasks) tâches aujourd'hui") }
        return parts.isEmpty ? "\(item.input.openTasks) tâches ouvertes" : parts.joined(separator: " · ")
    }

    private func listSummary(_ item: RadarClient) -> String {
        var parts: [String] = []
        let open = item.input.openTasks
        parts.append(open == 0 ? "Aucune tâche" : (open == 1 ? "1 tâche" : "\(open) tâches"))
        if let next = store.upcomingEvents(of: item.client).first {
            parts.append("RDV \(Fmt.relativeDay(next.start, now: store.now, calendar: store.calendar)) \(Fmt.time(next.start))")
        } else if let days = item.input.daysSinceContact {
            parts.append(days == 0 ? "contact aujourd'hui" : "dernier contact il y a \(days) j")
        }
        return parts.joined(separator: " · ")
    }
}

/// Un client placé sur le radar.
struct RadarClient: Identifiable {
    let client: PlanClient
    let score: Double
    let followUp: Bool
    let input: ClientAttentionInput
    var id: UUID { client.id }
}

/// Radar : cercles concentriques, le centre = urgent. Chaque client garde la même direction (ordre de création).
struct ClientRadar: View {
    let items: [RadarClient]
    let onSelect: (PlanClient) -> Void

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = size / 2
            ZStack {
                Circle().stroke(DS.Palette.hairline, lineWidth: 1).frame(width: size, height: size)
                Circle().stroke(DS.Palette.track.opacity(0.8), lineWidth: 1).frame(width: size * 0.68, height: size * 0.68)
                Circle().fill(DS.Palette.negative.opacity(0.10))
                    .overlay(Circle().stroke(DS.Palette.negative.opacity(0.35), lineWidth: 1))
                    .frame(width: size * 0.34, height: size * 0.34)
                Text("URGENT")
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(DS.Palette.negative.opacity(0.75))
                    .position(x: center.x, y: center.y + size * 0.17 - 10)

                ForEach(Array(sortedItems.enumerated()), id: \.element.id) { index, item in
                    let angle = Double(index) * 2.399963 - .pi / 2
                    let distance = (1 - item.score) * radius * 0.86 + radius * 0.06
                    let dot = 24 + 12 * item.score
                    Button { onSelect(item.client) } label: {
                        VStack(spacing: 3) {
                            ClientAvatar(initials: item.client.initials, color: DS.Palette.client(item.client.colorIndex),
                                         size: dot, glow: item.score >= ClientAttention.urgentThreshold)
                            Text(shortName(item.client.name))
                                .font(.system(size: 11, weight: item.score >= 0.5 ? .medium : .regular))
                                .foregroundStyle(item.score >= 0.5 ? DS.Palette.text : DS.Palette.textSecondary)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .opacity(item.score < 0.2 ? 0.6 : 1)
                    }
                    .buttonStyle(.plain)
                    .position(x: center.x + cos(angle) * distance, y: center.y + sin(angle) * distance)
                    .accessibilityLabel("\(item.client.name), \(item.score >= ClientAttention.urgentThreshold ? "urgent" : item.followUp ? "à relancer" : "calme")")
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 340)
        .animation(DS.Motion.spring, value: items.map(\.score))
    }

    /// Ordre stable : par date de création, pour qu'un client garde sa place sur le radar.
    private var sortedItems: [RadarClient] {
        items.sorted { $0.client.createdAt < $1.client.createdAt }
    }

    private func shortName(_ name: String) -> String {
        let first = name.split(separator: " ").first.map(String.init) ?? name
        return first.count > 12 ? String(first.prefix(11)) + "…" : first
    }
}
