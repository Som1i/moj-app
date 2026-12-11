import SwiftData
import SwiftUI

/// The habits tab: one live counter per bad habit, showing how long since the last slip.
struct HabitsScreen: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @AppStorage(WorkTimer.currencyKey) private var currency: String = WorkTimer.defaultCurrency

    @State private var editor: HabitRoute?
    @State private var showingSettings = false
    @State private var habitToReset: Habit?

    var body: some View {
        NavigationStack {
            ScrollView {
                ArrangeableStack(tab: .habits, spacing: Theme.space4, sections: [
                    ArrangeSection("header", L("Povzetek", "Summary")) { header.padding(.bottom, Theme.space2) },
                    ArrangeSection("habits", L("Navade", "Habits")) {
                        VStack(alignment: .leading, spacing: Theme.space4) {
                            if habits.isEmpty {
                                emptyState
                            } else {
                                ForEach(Array(habits.enumerated()), id: \.element.persistentModelID) { index, habit in
                                    HabitCard(habit: habit, currency: currency,
                                              onEdit: { editor = .edit(habit) },
                                              onReset: { habitToReset = habit })
                                        .appearEffect(index)
                                        .transition(.opacity)
                                }
                            }
                        }
                    },
                ])
                .padding(.horizontal, Theme.space4)
                .padding(.top, Theme.space2)
                .padding(.bottom, Theme.space8)
                .animation(Theme.animation, value: habits.map(\.persistentModelID))
            }
            .scrollIndicators(.hidden)
            .background { ScreenBackground() }
            .arrangeable(.habits)
            .navigationTitle(L("Navade", "Habits"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { toolbar }
            .sheet(item: $editor) { route in
                switch route {
                case .new(let preset): HabitEditorView(preset: preset)
                case .edit(let habit): HabitEditorView(habit: habit)
                }
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
            .confirmationDialog(
                L("Začneš znova?", "Start over?"),
                isPresented: Binding(get: { habitToReset != nil }, set: { if !$0 { habitToReset = nil } }),
                titleVisibility: .visible,
                presenting: habitToReset
            ) { habit in
                Button(L("Ponastavi števec", "Reset the counter"), role: .destructive) {
                    withAnimation(Theme.animation) { habit.reset() }
                    HabitReminders.sync(habit)
                }
            } message: { habit in
                Text(L("Števec za »\(habit.name)« se začne znova od zdaj. Najdaljši niz ostane shranjen.",
                       "The counter for “\(habit.name)” starts again from now. Your best streak is kept."))
            }
            .haptic(.warning, trigger: habits.map(\.resetDates.count))
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(L("Nastavitve", "Settings"), systemImage: "gearshape") { showingSettings = true }
                .tint(Theme.textPrimary)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                ForEach(HabitPreset.all) { preset in
                    Button(preset.name, systemImage: preset.icon) { editor = .new(preset) }
                }
                Divider()
                Button(L("Lastna navada", "Custom habit"), systemImage: "pencil") { editor = .new(nil) }
            } label: {
                Image(systemName: "plus").foregroundStyle(Theme.onButton)
            }
            .accessibilityLabel(L("Dodaj navado", "Add habit"))
            .menuStyle(.button)
            .appButton(.primary)
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: Theme.space1) {
            Text(habits.isEmpty
                 ? L("Začni spremljati", "Start tracking")
                 : L("Spremljaš: \(habits.count)", "Tracking: \(habits.count)"))
                .font(.stamp(13))
                .foregroundStyle(Theme.textSecondary)
            Text(L("Brez slabih navad", "Habit-free"))
                .font(.figure(32))
                .foregroundStyle(Theme.textPrimary)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Theme.space4) {
            VStack(alignment: .leading, spacing: Theme.space1) {
                Text(L("Izberi navado, ki jo opuščaš", "Pick a habit you're quitting"))
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                Text(L("Števec začne teči takoj in pokaže, koliko časa že zdržiš", "The counter starts right away and shows how long you've held out"))
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }

            VStack(spacing: 0) {
                ForEach(HabitPreset.all) { preset in
                    Button { editor = .new(preset) } label: {
                        HStack(spacing: Theme.space3) {
                            Image(systemName: preset.icon)
                                .font(.system(size: 17))
                                .foregroundStyle(Theme.textSecondary)
                                .frame(width: 24)
                            Text(preset.name)
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Image(systemName: "plus")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Theme.textMuted)
                        }
                        .frame(height: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(PressableStyle())
                    Divider().overlay(Theme.hairline)
                }
                Button { editor = .new(nil) } label: {
                    HStack(spacing: Theme.space3) {
                        Image(systemName: "pencil")
                            .font(.system(size: 17))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 24)
                        Text(L("Lastna navada", "Custom habit"))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Theme.textMuted)
                    }
                    .frame(height: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(PressableStyle())
            }
        }
        .card()
    }
}

// MARK: - Supporting views

private enum HabitRoute: Identifiable {
    case new(HabitPreset?)
    case edit(Habit)

    var id: String {
        switch self {
        case .new(let preset): "new-\(preset?.id ?? "custom")"
        case .edit(let habit): "edit-\(habit.persistentModelID.hashValue)"
        }
    }
}

/// One habit: the live clock since the last slip, the next milestone, and what it has saved.
private struct HabitCard: View {
    let habit: Habit
    let currency: String
    let onEdit: () -> Void
    let onReset: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let elapsed = habit.elapsed(at: now)
            let parts = StreakFormat.parts(elapsed)
            let milestone = HabitMilestone.next(after: elapsed)
            let progress = (elapsed - milestone.previous) / max(milestone.next - milestone.previous, 1)

            VStack(alignment: .leading, spacing: Theme.space4) {
                // Name row
                HStack(spacing: Theme.space2) {
                    Image(systemName: habit.icon)
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 24)
                    Text(habit.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Circle().fill(habit.color).frame(width: 8, height: 8)
                    Spacer()
                    Menu {
                        Button(L("Uredi", "Edit"), systemImage: "pencil", action: onEdit)
                        Button(L("Ponastavi števec", "Reset the counter"), systemImage: "arrow.counterclockwise", role: .destructive, action: onReset)
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 17))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 32, height: 32)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel(L("Možnosti", "Options"))
                }

                // The live clock, stamped like a punch clock.
                VStack(alignment: .leading, spacing: Theme.space1) {
                    HStack(alignment: .firstTextBaseline, spacing: Theme.space1) {
                        clockPart(parts.days, unit: L("d", "d"), big: true)
                        clockPart(parts.hours, unit: "h", big: true)
                        clockPart(parts.minutes, unit: "min", big: true)
                        clockPart(parts.seconds, unit: "s", big: false)
                    }
                    .contentTransition(.numericText())
                    .animation(Theme.quick, value: parts.seconds)

                    Text(L("Od \(habit.startDate.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Loc.locale)))",
                           "Since \(habit.startDate.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Loc.locale)))"))
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }

                // Next milestone
                VStack(alignment: .leading, spacing: Theme.space2) {
                    HStack {
                        Text(L("Naslednji cilj: \(HabitMilestone.title(milestone.next))",
                               "Next goal: \(HabitMilestone.title(milestone.next))"))
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Text(min(max(progress, 0), 1), format: .percent.precision(.fractionLength(0)))
                            .font(.stamp(13))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    ProgressBar(progress: progress)
                }

                // What it has saved
                let stats = statItems(at: now)
                if !stats.isEmpty {
                    HStack(alignment: .top, spacing: Theme.space4) {
                        ForEach(stats, id: \.label) { stat in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(stat.label)
                                    .font(.footnote)
                                    .foregroundStyle(Theme.textSecondary)
                                Text(stat.value)
                                    .font(.stamp(15, weight: .medium))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            .card()
            .contentShape(.rect(cornerRadius: Theme.cardRadius))
            .onTapGesture(perform: onEdit)
        }
    }

    private func clockPart(_ value: Int, unit: String, big: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(big && unit != "d" ? String(format: "%02d", value) : "\(value)")
                .font(.stamp(big ? 34 : 20, weight: .medium))
                .foregroundStyle(big ? Theme.textPrimary : Theme.textSecondary)
            Text(unit)
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
                .padding(.trailing, Theme.space1)
        }
    }

    private struct Stat { let label: String; let value: String }

    private func statItems(at now: Date) -> [Stat] {
        var items: [Stat] = []
        if habit.costPerDay > 0 {
            items.append(Stat(label: L("Prihranjeno", "Saved"),
                              value: Money.format(habit.moneySaved(at: now), code: currency)))
        }
        if habit.unitsPerDay > 0 {
            let avoided = Int(habit.unitsAvoided(at: now).rounded(.down))
            let unit = habit.unitName.isEmpty ? "" : " \(habit.unitName)"
            items.append(Stat(label: L("Izognjeno", "Avoided"), value: "\(avoided)\(unit)"))
        }
        if habit.longestStreak > 0 {
            items.append(Stat(label: L("Najdaljši niz", "Best streak"),
                              value: StreakFormat.short(habit.bestStreak(at: now))))
        }
        return items
    }
}

#Preview {
    let container = try! ModelContainer(
        for: TaskItem.self, WorkSession.self, Habit.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    container.mainContext.insert(Habit(name: "Kajenje", icon: "flame", colorIndex: 3,
                                       startDate: .now.addingTimeInterval(-5 * 86_400 - 3_700),
                                       costPerDay: 3, unitsPerDay: 10, unitName: "cigaret"))
    return HabitsScreen().modelContainer(container)
}
