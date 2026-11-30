import SwiftUI

/// Planning d'un jour au choix : semaine, frise, réorganisation, rendez-vous.
struct PlanningView: View {
    @Environment(PlannerStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        let day = store.calendar.startOfDay(for: router.planningDay)
        let proposal = store.proposal(for: day)
        let entries = TimelineBuilder.entries(day: day, proposal: proposal, store: store)
        let isPast = day < store.today

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xl) {
                    HStack(alignment: .firstTextBaseline) {
                        ScreenTitle(title: "Planning", subtitle: Fmt.capitalized(Fmt.longDay(day)))
                        Spacer()
                        if !store.calendar.isDate(day, inSameDayAs: store.today) {
                            Button("Aujourd'hui") { router.planningDay = store.today }
                                .buttonStyle(PillButtonStyle(height: 32))
                        }
                    }

                    HStack(spacing: DS.Space.xs) {
                        weekButton(-7, symbol: "chevron.left", label: "Semaine précédente", day: day)
                        WeekStrip(selected: day, today: store.today, calendar: store.calendar,
                                  dots: { store.dotColors(on: $0) },
                                  onSelect: { router.planningDay = $0 })
                        weekButton(7, symbol: "chevron.right", label: "Semaine suivante", day: day)
                    }

                    HStack(spacing: DS.Space.s) {
                        Button {
                            router.present(.adjust(day: day, reorder: true))
                        } label: {
                            Label("Réorganiser", systemImage: "wand.and.rays")
                        }
                        .buttonStyle(PillButtonStyle(prominent: true))
                        .disabled(isPast)

                        Button {
                            router.present(.newEvent(day: day))
                        } label: {
                            Label("Rendez-vous", systemImage: "plus")
                        }
                        .buttonStyle(PillButtonStyle())
                    }

                    if !proposal.significantChanges.isEmpty && !isPast {
                        AdjustBanner(count: proposal.significantChanges.count) {
                            router.present(.adjust(day: day, reorder: false))
                        }
                    }

                    if entries.isEmpty {
                        Text(isPast ? "Rien n'était prévu ce jour-là." : "Rien de prévu. Touche + pour ajouter une tâche.")
                            .font(.dsCallout)
                            .foregroundStyle(DS.Palette.textSecondary)
                            .dsCard()
                    } else {
                        DayTimelineView(entries: entries, now: store.now,
                                        onToggle: { store.toggleDone($0) },
                                        onOpenTask: { router.present(.editTask($0.id)) },
                                        onOpenEvent: { router.present(.editEvent($0.id)) })
                    }

                    let waiting = proposal.schedule.unplaced.filter { item in
                        !proposal.significantChanges.contains { $0.taskID == item.taskID }
                    }
                    if !waiting.isEmpty {
                        VStack(alignment: .leading, spacing: DS.Space.s) {
                            SectionLabel(text: "Sans créneau")
                            ForEach(waiting) { item in
                                Button { router.present(.editTask(item.taskID)) } label: {
                                    HStack {
                                        Text(item.title).foregroundStyle(DS.Palette.text)
                                        Spacer()
                                        Text(Fmt.duration(item.duration)).foregroundStyle(DS.Palette.textSecondary)
                                    }
                                    .font(.dsBody)
                                    .dsCard(padding: DS.Space.m + 2)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, DS.Space.screen)
                .padding(.top, DS.Space.s)
                .padding(.bottom, 140)
            }
            .scrollIndicators(.hidden)
            .background(ScreenBackground(glow: DS.Palette.slate, secondGlow: DS.Palette.sage))
            .toolbar(.hidden, for: .navigationBar)
        }
        .task(id: day) { store.placeNewTasks(on: day) }
    }

    private func weekButton(_ offset: Int, symbol: String, label: String, day: Date) -> some View {
        Button {
            router.planningDay = store.calendar.date(byAdding: .day, value: offset, to: day) ?? day
        } label: {
            Image(systemName: symbol)
                .font(.system(.footnote, weight: .semibold))
                .foregroundStyle(DS.Palette.textSecondary)
                .frame(width: 28, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
