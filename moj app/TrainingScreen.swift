import Charts
import SwiftData
import SwiftUI

// MARK: - Fitness home

/// The fitness tab, laid out like Bevel's: today, routines, muscle freshness, this week, history.
struct TrainingScreen: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @Query(sort: \Routine.createdAt) private var routines: [Routine]
    @AppStorage(TrainingSettings.restKey) private var restSeconds = 90

    @State private var open: Workout?
    @State private var routineEditor: RoutineRoute?
    @State private var showingLibrary = false
    @State private var showingSettings = false
    @State private var started = 0

    private var active: Workout? { workouts.first { $0.isActive && !$0.entries.isEmpty } }
    private var today: [Workout] {
        workouts.filter { $0.finishedAt != nil && Loc.calendar.isDateInToday($0.date) }
    }
    private var history: [Workout] {
        workouts.filter { !$0.isActive && !Loc.calendar.isDateInToday($0.date) && !$0.entries.isEmpty }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                ArrangeableStack(tab: .training, sections: [
                    ArrangeSection("today", L("Danes", "Today")) { todaySection },
                    ArrangeSection("routines", L("Rutine", "Routines")) { routinesSection },
                    ArrangeSection("freshness", L("Svežina mišic", "Muscle freshness")) { freshnessSection },
                    ArrangeSection("week", L("Ta teden", "This week")) { weekSection },
                    ArrangeSection("history", L("Zgodovina", "History")) { if !history.isEmpty { historySection } },
                ])
                .padding(.horizontal, Theme.space4)
                .padding(.top, Theme.space2)
                .padding(.bottom, Theme.space8)
                .animation(Theme.animation, value: workouts.map(\.persistentModelID))
                .animation(Theme.animation, value: routines.map(\.persistentModelID))
            }
            .scrollIndicators(.hidden)
            .background { ScreenBackground() }
            .arrangeable(.training)
            .navigationTitle(L("Fitnes", "Fitness"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L("Nastavitve", "Settings"), systemImage: "gearshape") { showingSettings = true }
                        .tint(Theme.textPrimary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(L("Začni prazen trening", "Start empty workout"), systemImage: "plus", action: startEmpty)
                        Button(L("Nova rutina", "New routine"), systemImage: "list.bullet.clipboard") { routineEditor = .new }
                        Button(L("Knjižnica vaj", "Exercise library"), systemImage: "books.vertical") { showingLibrary = true }
                        Divider()
                        Picker(selection: $restSeconds) {
                            ForEach(TrainingSettings.restOptions, id: \.self) { Text(TrainingSettings.restLabel($0)).tag($0) }
                        } label: {
                            Label(L("Privzeti počitek", "Default rest"), systemImage: "timer")
                        }
                        .pickerStyle(.menu)
                    } label: {
                        Label(L("Več", "More"), systemImage: "ellipsis")
                    }
                    .tint(Theme.textPrimary)
                }
            }
            .sheet(item: $open) { WorkoutView(workout: $0) }
            .sheet(item: $routineEditor) { route in
                switch route {
                case .new: RoutineEditorView(routine: nil)
                case .edit(let routine): RoutineEditorView(routine: routine)
                }
            }
            .sheet(isPresented: $showingLibrary) {
                NavigationStack { ExerciseLibraryView(onPick: nil) }.themed()
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
            .haptic(.impact(weight: .medium), trigger: started)
        }
    }

    // MARK: Sections

    private func sectionHeader(_ title: String, action: (() -> Void)? = nil) -> some View {
        HStack {
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            if let action {
                Button(action: action) {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .frame(width: 20, height: 20)
                }
                .appButton(.secondary, circle: true)
                .buttonBorderShape(.circle)
                .accessibilityLabel(L("Dodaj", "Add"))
            }
        }
        .padding(.horizontal, Theme.space1)
    }

    private var todaySection: some View {
        VStack(alignment: .leading, spacing: Theme.space3) {
            sectionHeader(L("Danes", "Today"), action: startEmpty)
            if let active {
                ActiveWorkoutCard(workout: active) { open = active }
            }
            ForEach(today) { workout in
                WorkoutCard(workout: workout) { open = workout }
                    .contextMenu { workoutMenu(workout) }
            }
            if active == nil && today.isEmpty {
                VStack(alignment: .leading, spacing: Theme.space3) {
                    Text(L("Danes še brez treninga.", "No workout yet today."))
                        .font(.body.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                    Text(routines.isEmpty
                         ? L("Začni prazen trening ali si spodaj ustvari rutino.", "Start an empty workout or make a routine below.")
                         : L("Izberi rutino spodaj ali začni prazen trening.", "Pick a routine below or start an empty workout."))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                    Button(action: startEmpty) {
                        Label(L("Prazen trening", "Empty workout"), systemImage: "plus")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, Theme.space2)
                    }
                    .appButton(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            }
        }
    }

    private var routinesSection: some View {
        VStack(alignment: .leading, spacing: Theme.space3) {
            sectionHeader(L("Rutine", "Routines")) { routineEditor = .new }
            if routines.isEmpty {
                Button { routineEditor = .new } label: {
                    HStack(spacing: Theme.space3) {
                        Image(systemName: "list.bullet.clipboard")
                            .font(.title2)
                            .foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("Ustvari prvo rutino", "Create your first routine"))
                                .font(.body.weight(.medium))
                                .foregroundStyle(Theme.textPrimary)
                            Text(L("Npr. Push, Pull, Noge. Začneš jo z enim dotikom.", "E.g. Push, Pull, Legs. Start it with one tap."))
                                .font(.subheadline)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .card()
                }
                .buttonStyle(PressableStyle())
            } else {
                ForEach(routines) { routine in
                    RoutineCard(routine: routine,
                                onStart: { start(routine) },
                                onEdit: { routineEditor = .edit(routine) })
                        .contextMenu {
                            Button(L("Začni", "Start"), systemImage: "play.fill") { start(routine) }
                            Button(L("Uredi", "Edit"), systemImage: "pencil") { routineEditor = .edit(routine) }
                            Button(L("Podvoji", "Duplicate"), systemImage: "plus.square.on.square") {
                                let copy = Routine(name: routine.name + L(" (kopija)", " (copy)"),
                                                   items: routine.items.map { var item = $0; item.id = UUID(); return item })
                                modelContext.insert(copy)
                            }
                            Button(L("Izbriši", "Delete"), systemImage: "trash", role: .destructive) {
                                withAnimation(Theme.animation) { modelContext.delete(routine) }
                            }
                        }
                }
            }
        }
    }

    private var freshnessSection: some View {
        let freshness = MuscleFreshness.freshness(workouts)
        let weekly = MuscleFreshness.weeklySets(thisWeek)
        return VStack(alignment: .leading, spacing: Theme.space3) {
            sectionHeader(L("Svežina mišic", "Muscle freshness"))
            VStack(spacing: Theme.space3) {
                ForEach(MuscleGroup.allCases) { group in
                    let value = freshness[group] ?? 1
                    HStack(spacing: Theme.space3) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(group.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Theme.textPrimary)
                            Text(L("\(weekly[group] ?? 0) serij ta teden", "\(weekly[group] ?? 0) sets this week"))
                                .font(.caption)
                                .foregroundStyle(Theme.textMuted)
                        }
                        .frame(width: 112, alignment: .leading)
                        Gauge(value: value) { EmptyView() }
                            .gaugeStyle(.accessoryLinearCapacity)
                            .tint(freshnessColor(value))
                        Text("\(Int((value * 100).rounded())) %")
                            .font(.stamp(13))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                Text(L("Ocena iz tvojih serij zadnjih 3 dni.", "An estimate from your sets over the last 3 days."))
                    .font(.caption)
                    .foregroundStyle(Theme.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .card()
        }
    }

    private func freshnessColor(_ value: Double) -> Color {
        value > 0.75 ? Theme.accent : value > 0.4 ? .orange : .red
    }

    private var thisWeek: [Workout] {
        let week = Loc.calendar.dateInterval(of: .weekOfYear, for: .now)
        return workouts.filter { week?.contains($0.date) ?? false }
    }

    private var weekSection: some View {
        let week = thisWeek
        let minutes = week.compactMap(\.duration).reduce(0, +) / 60
        return VStack(alignment: .leading, spacing: Theme.space3) {
            sectionHeader(L("Ta teden", "This week"))
            HStack(alignment: .firstTextBaseline) {
                stat("\(week.count)", L("treningov", "workouts"))
                Spacer()
                stat("\(week.reduce(0) { $0 + $1.totalSets })", L("serij", "sets"))
                Spacer()
                stat(week.reduce(0) { $0 + $1.volume }.formatted(.number.notation(.compactName).precision(.fractionLength(0...1))), L("kg volumna", "kg volume"))
                Spacer()
                stat("\(Int(minutes))", L("minut", "minutes"))
            }
            .card()
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.figure(24, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .contentTransition(.numericText())
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: Theme.space3) {
            sectionHeader(L("Zgodovina", "History"))
            ForEach(history) { workout in
                WorkoutCard(workout: workout) { open = workout }
                    .contextMenu { workoutMenu(workout) }
            }
        }
    }

    @ViewBuilder
    private func workoutMenu(_ workout: Workout) -> some View {
        Button(L("Ponovi trening", "Repeat workout"), systemImage: "arrow.clockwise") {
            let copy = workout.repeated()
            modelContext.insert(copy)
            started += 1
            open = copy
        }
        if workout.routine == nil {
            Button(L("Shrani kot rutino", "Save as routine"), systemImage: "list.bullet.clipboard") {
                let routine = Routine(name: workout.title.isEmpty ? L("Rutina", "Routine") : workout.title,
                                      items: workout.sortedEntries.map { RoutineItem(entry: $0) })
                modelContext.insert(routine)
                workout.routine = routine
            }
        }
        Button(L("Izbriši", "Delete"), systemImage: "trash", role: .destructive) {
            withAnimation(Theme.animation) { modelContext.delete(workout) }
        }
    }

    // MARK: Actions

    private func startEmpty() {
        let workout = Workout()
        modelContext.insert(workout)
        started += 1
        open = workout
    }

    private func start(_ routine: Routine) {
        let workout = routine.makeWorkout()
        modelContext.insert(workout)
        started += 1
        open = workout
    }
}

private enum RoutineRoute: Identifiable {
    case new
    case edit(Routine)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let routine): "\(routine.persistentModelID.hashValue)"
        }
    }
}

// MARK: - Home cards

/// The session that's running, with a live timer and how many sets are ticked off.
private struct ActiveWorkoutCard: View {
    let workout: Workout
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: Theme.space3) {
                HStack(alignment: .firstTextBaseline) {
                    Label(L("V teku", "In progress"), systemImage: "figure.strengthtraining.traditional")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                    Spacer()
                    Text(workout.date, style: .timer)
                        .font(.figure(17, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                Text(workout.title.isEmpty ? L("Trening", "Workout") : workout.title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                ProgressBar(progress: workout.totalSets == 0 ? 0 : Double(workout.doneSets) / Double(workout.totalSets))
                HStack {
                    Text(L("\(workout.doneSets) od \(workout.totalSets) serij", "\(workout.doneSets) of \(workout.totalSets) sets"))
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text(L("Nadaljuj", "Resume"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .card()
        }
        .buttonStyle(PressableStyle())
    }
}

private struct RoutineCard: View {
    let routine: Routine
    let onStart: () -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Theme.space3) {
            VStack(alignment: .leading, spacing: Theme.space2) {
                Text(routine.name.isEmpty ? L("Rutina", "Routine") : routine.name)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                if !routine.groups.isEmpty {
                    HStack(spacing: Theme.space1) {
                        ForEach(routine.groups) { group in
                            Text(group.title)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Theme.textPrimary)
                                .padding(.horizontal, Theme.space2)
                                .padding(.vertical, 3)
                                .background(Color.primary.opacity(0.06), in: .capsule)
                        }
                    }
                }
                if !routine.items.isEmpty {
                    Text(routine.items.map { $0.name.capitalized }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            Button(action: onStart) {
                Image(systemName: "play.fill")
                    .font(.title3)
                    .frame(width: 28, height: 28)
            }
            .appButton(.primary, circle: true)
            .buttonBorderShape(.circle)
            .accessibilityLabel(L("Začni rutino", "Start routine"))
        }
        .card()
        .contentShape(.rect(cornerRadius: Theme.cardRadius))
        .onTapGesture(perform: onEdit)
    }

    private var subtitle: String {
        let count = L("\(routine.items.count) vaj", "\(routine.items.count) exercises")
        guard let last = routine.lastDone else { return count }
        let date = last.formatted(.dateTime.day().month(.abbreviated).locale(Loc.locale))
        return count + " · " + L("zadnjič \(date)", "last \(date)")
    }
}

/// A finished session: name, exercises and totals.
private struct WorkoutCard: View {
    let workout: Workout
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: Theme.space2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(workout.title.isEmpty ? L("Trening", "Workout") : workout.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(workout.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Loc.locale)))
                        .font(.stamp(13))
                        .foregroundStyle(Theme.textSecondary)
                }
                if !workout.entries.isEmpty {
                    Text(workout.sortedEntries.map { $0.exerciseName.capitalized }.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                HStack(spacing: Theme.space4) {
                    metric("clock", workout.duration.map { "\(Int($0 / 60)) min" } ?? "–")
                    metric("square.stack.3d.up", L("\(workout.totalSets) serij", "\(workout.totalSets) sets"))
                    metric("scalemass", "\(workout.volume.formatted(.number.precision(.fractionLength(0)))) kg")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: Theme.space4)
        }
        .buttonStyle(PressableStyle())
    }

    private func metric(_ icon: String, _ text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.stamp(12))
            .foregroundStyle(Theme.textMuted)
    }
}

// MARK: - Set grid

/// Set rows as Bevel/Hevy lay them out: set · previous · kg · reps · tick.
private struct SetRows: View {
    @Binding var sets: [SetLog]
    var previous: [SetLog] = []
    var tracksDone = false
    var focus: FocusState<Bool>.Binding
    var onDone: () -> Void = {}
    var onAdd: () -> Void = {}

    var body: some View {
        VStack(spacing: Theme.space1) {
            HStack(spacing: Theme.space2) {
                Text(L("Serija", "Set")).frame(width: 44, alignment: .leading)
                if tracksDone {
                    Text(L("Prejšnje", "Previous")).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Spacer()
                }
                Text("kg").frame(width: 72)
                Text(L("Pon.", "Reps")).frame(width: 60)
                if tracksDone { Image(systemName: "checkmark").frame(width: 36) }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(Theme.textMuted)
            .padding(.horizontal, 6)

            ForEach($sets) { $set in
                let index = sets.firstIndex { $0.id == set.id } ?? 0
                HStack(spacing: Theme.space2) {
                    Menu {
                        Button(L("Podvoji serijo", "Duplicate set"), systemImage: "plus.square.on.square") {
                            withAnimation(Theme.quick) { sets.insert(SetLog(reps: set.reps, weight: set.weight), at: index + 1) }
                        }
                        Button(L("Izbriši serijo", "Delete set"), systemImage: "trash", role: .destructive) {
                            let id = set.id
                            withAnimation(Theme.quick) { sets.removeAll { $0.id == id } }
                        }
                    } label: {
                        Text("\(index + 1)")
                            .font(.figure(15, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 30, height: 30)
                            .background(Color.primary.opacity(0.06), in: .circle)
                    }
                    .frame(width: 44, alignment: .leading)

                    if tracksDone {
                        Text(previousText(index))
                            .font(.stamp(13))
                            .foregroundStyle(Theme.textMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Spacer()
                    }

                    numberField(TextField("0", value: $set.weight, format: .number), width: 72, decimal: true)
                    numberField(TextField("0", value: $set.reps, format: .number), width: 60, decimal: false)

                    if tracksDone {
                        Button {
                            focus.wrappedValue = false
                            withAnimation(Theme.quick) { set.done.toggle() }
                            if set.done { onDone() }
                        } label: {
                            Image(systemName: set.done ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 26))
                                .foregroundStyle(set.done ? Theme.accent : Theme.textMuted)
                                .contentTransition(.symbolEffect(.replace))
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.plain)
                        .haptic(.success, trigger: set.done)
                        .accessibilityLabel(L("Serija opravljena", "Set done"))
                    }
                }
                .padding(.vertical, 3)
                .padding(.horizontal, 6)
                .background(set.done ? Theme.accent.opacity(0.12) : .clear,
                            in: .rect(cornerRadius: 10, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Button {
                let last = sets.last ?? SetLog()
                withAnimation(Theme.quick) { sets.append(SetLog(reps: last.reps, weight: last.weight)) }
                onAdd()
            } label: {
                Label(L("Dodaj serijo", "Add set"), systemImage: "plus")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .appButton(.secondary)
            .padding(.top, Theme.space2)
        }
    }

    private func numberField(_ field: TextField<Text>, width: CGFloat, decimal: Bool) -> some View {
        field
            #if os(iOS)
            .keyboardType(decimal ? .decimalPad : .numberPad)
            #endif
            .focused(focus)
            .multilineTextAlignment(.center)
            .font(.figure(17, weight: .semibold))
            .foregroundStyle(Theme.textPrimary)
            .frame(width: width, height: 34)
            .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 8, style: .continuous))
    }

    private func previousText(_ index: Int) -> String {
        guard index < previous.count else { return "–" }
        let set = previous[index]
        return set.weight > 0 ? "\(set.weight.formatted()) × \(set.reps)" : "\(set.reps)"
    }
}

// MARK: - Live workout

struct WorkoutView: View {
    @Bindable var workout: Workout
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @AppStorage(TrainingSettings.restKey) private var restSeconds = 90

    @State private var pickingExercise = false
    @State private var about: ExerciseInfo?
    @State private var setsAdded = 0
    @State private var restEnd: Date?
    @State private var restsFinished = 0
    @State private var finished = false
    @State private var confirmingDiscard = false
    /// Last session's sets and the best weight ever, per exercise, read once instead of on every keystroke.
    @State private var previous: [String: [SetLog]] = [:]
    @State private var bests: [String: Double] = [:]
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            Group {
                if finished {
                    WorkoutSummaryView(workout: workout, records: records) { dismiss() }
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                } else {
                    logging
                }
            }
            .navigationDestination(item: $about) { ExerciseDetailView(exercise: $0) }
        }
        .themed()
        .presentationDetents([.large])
        .task { loadHistory() }
        // A session closed without any exercise isn't worth keeping.
        .onDisappear {
            if workout.entries.isEmpty && workout.notes.isEmpty {
                modelContext.delete(workout)
            }
        }
    }

    private var logging: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.space4) {
                header

                ForEach(workout.sortedEntries) { entry in
                    ExerciseCard(entry: entry,
                                 previous: previous[entry.exerciseID] ?? [],
                                 previousBest: bests[entry.exerciseID] ?? 0,
                                 focus: $typing,
                                 onSetDone: startRest,
                                 onAddSet: { setsAdded += 1 },
                                 onAbout: { about = ExerciseLibrary.byID[entry.exerciseID] },
                                 onRemove: {
                                     withAnimation(Theme.animation) {
                                         workout.entries.removeAll { $0.persistentModelID == entry.persistentModelID }
                                         modelContext.delete(entry)
                                     }
                                 })
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }

                Button { pickingExercise = true } label: {
                    Label(L("Dodaj vajo", "Add exercise"), systemImage: "plus")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .appButton(.primary)
                .foregroundStyle(Theme.onButton)

                VStack(alignment: .leading, spacing: Theme.space2) {
                    MetaLabel(L("Opombe treninga", "Workout notes"))
                    TextField(L("Kako je šlo, počutje, spanje …", "How it went, energy, sleep …"), text: $workout.notes, axis: .vertical)
                        .lineLimit(2...8)
                }
                .card()
            }
            .padding(.horizontal, Theme.space4)
            .padding(.bottom, Theme.space8)
            .animation(Theme.animation, value: workout.entries.count)
        }
        .scrollDismissesKeyboard(.interactively)
        .background { ScreenBackground() }
        .navigationTitle(L("Trening", "Workout"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker(selection: $restSeconds) {
                        ForEach(TrainingSettings.restOptions, id: \.self) { Text(TrainingSettings.restLabel($0)).tag($0) }
                    } label: {
                        Label(L("Počitek med serijami", "Rest between sets"), systemImage: "timer")
                    }
                    .pickerStyle(.menu)
                    Divider()
                    Button(L("Zavrzi trening", "Discard workout"), systemImage: "trash", role: .destructive) {
                        confirmingDiscard = true
                    }
                } label: {
                    Label(L("Več", "More"), systemImage: "ellipsis")
                }
                .tint(Theme.textPrimary)
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("Končaj", "Finish"), action: finish)
                    .appButton(.primary)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(L("Končano", "Done")) { typing = false }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let restEnd, restEnd > .now {
                restBar(until: restEnd)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task(id: restEnd) {
            guard let end = restEnd else { return }
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            withAnimation(Theme.animation) { restEnd = nil }
            restsFinished += 1
        }
        .haptic(.warning, trigger: restsFinished)
        .haptic(.impact(weight: .light), trigger: setsAdded)
        .haptic(.success, trigger: workout.entries.count)
        .sheet(isPresented: $pickingExercise) {
            NavigationStack {
                ExerciseLibraryView { exercise in
                    add(exercise)
                    pickingExercise = false
                }
            }
            .themed()
        }
        .confirmationDialog(L("Zavržeš trening?", "Discard this workout?"), isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button(L("Zavrzi", "Discard"), role: .destructive) {
                modelContext.delete(workout)
                dismiss()
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Theme.space3) {
            TextField(L("Ime treninga", "Workout name"), text: $workout.title)
                .font(.figure(28, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            HStack(alignment: .firstTextBaseline, spacing: Theme.space5) {
                VStack(alignment: .leading, spacing: 2) {
                    Group {
                        if workout.isActive {
                            Text(workout.date, style: .timer)
                        } else {
                            Text(workout.duration.map { "\(Int($0 / 60)) min" } ?? "–")
                        }
                    }
                    .font(.figure(20, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    Text(L("trajanje", "duration")).font(.caption).foregroundStyle(Theme.textSecondary)
                }
                headerStat("\(workout.doneSets)/\(workout.totalSets)", L("serij", "sets"))
                headerStat(workout.volume.formatted(.number.precision(.fractionLength(0))), "kg")
                Spacer()
            }
            DatePicker(L("Začetek", "Started"), selection: $workout.date)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.top, Theme.space2)
    }

    private func headerStat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.figure(20, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .contentTransition(.numericText())
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
        }
    }

    private func restBar(until end: Date) -> some View {
        HStack(spacing: Theme.space3) {
            Image(systemName: "timer").foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 0) {
                Text(L("Počitek", "Rest")).font(.footnote).foregroundStyle(Theme.textSecondary)
                Text(timerInterval: Date.now...end, countsDown: true)
                    .font(.figure(22))
                    .foregroundStyle(Theme.textPrimary)
            }
            Spacer()
            Button("+15 s") { restEnd = end.addingTimeInterval(15) }
                .appButton(.secondary)
            Button(L("Preskoči", "Skip")) { withAnimation(Theme.animation) { restEnd = nil } }
                .appButton(.primary)
        }
        .padding(.horizontal, Theme.space4)
        .padding(.vertical, Theme.space3)
        .glassEffect(.regular, in: .rect(cornerRadius: Theme.cardRadius))
        .padding(.horizontal, Theme.space4)
        .padding(.bottom, Theme.space2)
    }

    /// Exercises where this session beat the heaviest weight ever logged.
    private var records: [String] {
        workout.sortedEntries.compactMap { entry in
            let best = bests[entry.exerciseID] ?? 0
            let top = entry.sets.map(\.weight).max() ?? 0
            return best > 0 && top > best ? "\(entry.exerciseName.capitalized) · \(top.formatted()) kg" : nil
        }
    }

    private func startRest() {
        withAnimation(Theme.animation) { restEnd = .now.addingTimeInterval(TimeInterval(restSeconds)) }
    }

    private func finish() {
        typing = false
        guard !workout.entries.isEmpty else { dismiss(); return }
        if workout.finishedAt == nil { workout.finishedAt = .now }
        withAnimation(Theme.animation) {
            restEnd = nil
            finished = true
        }
    }

    private func add(_ exercise: ExerciseInfo) {
        let sets = previous[exercise.id]?.map { SetLog(reps: $0.reps, weight: $0.weight) } ?? [SetLog(), SetLog(), SetLog()]
        let entry = WorkoutEntry(exercise: exercise, order: (workout.entries.map(\.order).max() ?? -1) + 1, sets: sets)
        withAnimation(Theme.animation) { workout.entries.append(entry) }
    }

    private func loadHistory() {
        let others = ((try? modelContext.fetch(FetchDescriptor<WorkoutEntry>())) ?? [])
            .filter { $0.workout != nil && $0.workout?.persistentModelID != workout.persistentModelID }
        var latest: [String: (Date, [SetLog])] = [:]
        var best: [String: Double] = [:]
        for entry in others {
            let date = entry.workout?.date ?? .distantPast
            if date > latest[entry.exerciseID]?.0 ?? .distantPast { latest[entry.exerciseID] = (date, entry.sets) }
            best[entry.exerciseID] = max(best[entry.exerciseID] ?? 0, entry.sets.map(\.weight).max() ?? 0)
        }
        previous = latest.mapValues(\.1)
        bests = best
    }
}

/// One exercise in the live workout: animation, … menu, notes and the set grid.
private struct ExerciseCard: View {
    @Bindable var entry: WorkoutEntry
    let previous: [SetLog]
    let previousBest: Double
    var focus: FocusState<Bool>.Binding
    let onSetDone: () -> Void
    let onAddSet: () -> Void
    let onAbout: () -> Void
    let onRemove: () -> Void
    @State private var showingNotes = false

    private var exercise: ExerciseInfo? { ExerciseLibrary.byID[entry.exerciseID] }
    private var isRecord: Bool { previousBest > 0 && (entry.sets.map(\.weight).max() ?? 0) > previousBest }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.space3) {
            HStack(spacing: Theme.space3) {
                Button(action: onAbout) {
                    HStack(spacing: Theme.space3) {
                        if let exercise {
                            ExerciseMediaView(exercise: exercise, animated: true)
                                .frame(width: 56, height: 56)
                                .clipShape(.rect(cornerRadius: 12, style: .continuous))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.exerciseName.capitalized)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Theme.accent)
                                .multilineTextAlignment(.leading)
                                .lineLimit(2)
                            if let exercise {
                                Text("\(exercise.target.capitalized) · \(exercise.equipment)")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(exercise == nil)

                Spacer(minLength: 0)

                Button {
                    withAnimation(Theme.quick) { entry.restOn.toggle() }
                } label: {
                    Image(systemName: entry.restOn ? "timer" : "timer.circle")
                        .font(.body.weight(.medium))
                        .foregroundStyle(entry.restOn ? Theme.accent : Theme.textMuted)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(entry.restOn ? L("Počitek vklopljen", "Rest timer on") : L("Počitek izklopljen", "Rest timer off"))

                Menu {
                    if exercise != nil {
                        Button(L("O vaji", "About exercise"), systemImage: "info.circle", action: onAbout)
                    }
                    Button(entry.restOn ? L("Izklopi počitek", "Turn rest off") : L("Vklopi počitek", "Turn rest on"),
                           systemImage: "timer") { entry.restOn.toggle() }
                    Button(L("Dodaj opombo", "Add note"), systemImage: "note.text") {
                        withAnimation(Theme.quick) { showingNotes = true }
                    }
                    Divider()
                    Button(L("Odstrani vajo", "Remove exercise"), systemImage: "trash", role: .destructive, action: onRemove)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 32, height: 32)
                        .contentShape(.rect)
                }
            }

            if isRecord {
                Label(L("Nov rekord", "New record"), systemImage: "trophy.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .transition(.scale.combined(with: .opacity))
            }

            if showingNotes || !entry.notes.isEmpty {
                TextField(L("Opomba k vaji", "Exercise note"), text: $entry.notes, axis: .vertical)
                    .font(.subheadline)
                    .lineLimit(1...5)
                    .padding(Theme.space2)
                    .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 8, style: .continuous))
            }

            SetRows(sets: $entry.sets, previous: previous, tracksDone: true, focus: focus,
                    onDone: { if entry.restOn { onSetDone() } }, onAdd: onAddSet)
        }
        .card(padding: Theme.space4)
        .animation(Theme.quick, value: isRecord)
        .haptic(.success, trigger: isRecord)
    }
}

/// Shown in place of the log after "Končaj": totals, records, and saving back to the routine.
private struct WorkoutSummaryView: View {
    @Bindable var workout: Workout
    let records: [String]
    let onClose: () -> Void
    @Environment(\.modelContext) private var modelContext
    @State private var appeared = false
    @State private var savedRoutine = false

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.space5) {
                VStack(spacing: Theme.space2) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(Theme.accent)
                        .symbolEffect(.bounce, value: appeared)
                    Text(L("Trening končan", "Workout complete"))
                        .font(.figure(28, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    if !workout.title.isEmpty {
                        Text(workout.title).font(.body).foregroundStyle(Theme.textSecondary)
                    }
                }
                .padding(.top, Theme.space6)

                HStack {
                    stat(workout.duration.map { "\(Int($0 / 60))" } ?? "–", "min")
                    Spacer()
                    stat("\(workout.doneSets > 0 ? workout.doneSets : workout.totalSets)", L("serij", "sets"))
                    Spacer()
                    stat(workout.volume.formatted(.number.precision(.fractionLength(0))), L("kg volumna", "kg volume"))
                }
                .card()

                if !records.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.space2) {
                        MetaLabel(L("Novi rekordi", "New records"))
                        ForEach(records, id: \.self) { record in
                            Label(record, systemImage: "trophy.fill")
                                .font(.body.weight(.medium))
                                .foregroundStyle(Theme.textPrimary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                }

                VStack(alignment: .leading, spacing: Theme.space2) {
                    MetaLabel(L("Vaje", "Exercises"))
                    ForEach(workout.sortedEntries) { entry in
                        HStack(alignment: .firstTextBaseline) {
                            Text(entry.exerciseName.capitalized)
                                .font(.subheadline)
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            Text(entry.summary)
                                .font(.stamp(13))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()

                VStack(spacing: Theme.space2) {
                    if let routine = workout.routine {
                        Button {
                            routine.update(from: workout)
                            onClose()
                        } label: {
                            Text(L("Posodobi rutino »\(routine.name)«", "Update routine “\(routine.name)”"))
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .appButton(.primary)
                    } else {
                        Button {
                            let routine = Routine(name: workout.title.isEmpty ? L("Rutina", "Routine") : workout.title,
                                                  items: workout.sortedEntries.map { RoutineItem(entry: $0) })
                            modelContext.insert(routine)
                            workout.routine = routine
                            withAnimation(Theme.quick) { savedRoutine = true }
                        } label: {
                            Label(savedRoutine ? L("Shranjeno kot rutina", "Saved as routine") : L("Shrani kot rutino", "Save as routine"),
                                  systemImage: savedRoutine ? "checkmark" : "list.bullet.clipboard")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .appButton(.secondary)
                        .disabled(savedRoutine)
                    }
                    if workout.routine == nil || savedRoutine {
                        Button(action: onClose) { doneLabel }
                            .appButton(.primary)
                    } else {
                        Button(action: onClose) { doneLabel }
                            .appButton(.secondary)
                    }
                }
            }
            .padding(.horizontal, Theme.space4)
            .padding(.bottom, Theme.space8)
        }
        .scrollIndicators(.hidden)
        .background { ScreenBackground() }
        .navigationTitle(L("Povzetek", "Summary"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear { appeared = true }
        .haptic(.success, trigger: appeared)
    }

    private var doneLabel: some View {
        Text(L("Končano", "Done"))
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 44)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.figure(26, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
        }
    }
}

// MARK: - Routine editor

/// Build or edit a routine as a draft; nothing is stored until "Shrani".
struct RoutineEditorView: View {
    let routine: Routine?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var items: [RoutineItem]
    @State private var picking = false
    @State private var about: ExerciseInfo?
    @FocusState private var typing: Bool

    init(routine: Routine?) {
        self.routine = routine
        _name = State(initialValue: routine?.name ?? "")
        _items = State(initialValue: routine?.items ?? [])
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.space4) {
                    TextField(L("Ime rutine, npr. Push", "Routine name, e.g. Push"), text: $name)
                        .font(.figure(28, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.top, Theme.space2)

                    ForEach($items) { $item in
                        RoutineItemCard(item: $item, focus: $typing,
                                        onAbout: { about = ExerciseLibrary.byID[item.exerciseID] },
                                        onMove: { move(item.id, by: $0) },
                                        onRemove: {
                                            let id = item.id
                                            withAnimation(Theme.animation) { items.removeAll { $0.id == id } }
                                        })
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }

                    Button { picking = true } label: {
                        Label(L("Dodaj vajo", "Add exercise"), systemImage: "plus")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .appButton(.primary)
                    .foregroundStyle(Theme.onButton)
                }
                .padding(.horizontal, Theme.space4)
                .padding(.bottom, Theme.space8)
                .animation(Theme.animation, value: items.map(\.id))
            }
            .scrollDismissesKeyboard(.interactively)
            .background { ScreenBackground() }
            .navigationTitle(routine == nil ? L("Nova rutina", "New routine") : L("Uredi rutino", "Edit routine"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Shrani", "Save"), action: save)
                        .appButton(.primary)
                        .disabled(items.isEmpty && name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L("Končano", "Done")) { typing = false }
                }
            }
            .sheet(isPresented: $picking) {
                NavigationStack {
                    ExerciseLibraryView { exercise in
                        withAnimation(Theme.animation) { items.append(RoutineItem(exercise: exercise)) }
                        picking = false
                    }
                }
                .themed()
            }
            .navigationDestination(item: $about) { ExerciseDetailView(exercise: $0) }
            .haptic(.success, trigger: items.count)
        }
        .themed()
    }

    private func move(_ id: UUID, by offset: Int) {
        guard let from = items.firstIndex(where: { $0.id == id }) else { return }
        let to = from + offset
        guard items.indices.contains(to) else { return }
        withAnimation(Theme.animation) { items.swapAt(from, to) }
    }

    private func save() {
        typing = false
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let finalName = trimmed.isEmpty ? L("Rutina", "Routine") : trimmed
        if let routine {
            routine.name = finalName
            routine.items = items
        } else {
            modelContext.insert(Routine(name: finalName, items: items))
        }
        dismiss()
    }
}

private struct RoutineItemCard: View {
    @Binding var item: RoutineItem
    var focus: FocusState<Bool>.Binding
    let onAbout: () -> Void
    let onMove: (Int) -> Void
    let onRemove: () -> Void

    private var exercise: ExerciseInfo? { ExerciseLibrary.byID[item.exerciseID] }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.space3) {
            HStack(spacing: Theme.space3) {
                Button(action: onAbout) {
                    HStack(spacing: Theme.space3) {
                        if let exercise {
                            ExerciseMediaView(exercise: exercise)
                                .frame(width: 48, height: 48)
                                .clipShape(.rect(cornerRadius: 10, style: .continuous))
                        }
                        Text(item.name.capitalized)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                    }
                }
                .buttonStyle(.plain)
                .disabled(exercise == nil)
                Spacer(minLength: 0)
                Menu {
                    Button(L("Premakni gor", "Move up"), systemImage: "arrow.up") { onMove(-1) }
                    Button(L("Premakni dol", "Move down"), systemImage: "arrow.down") { onMove(1) }
                    Button(item.restOn ? L("Izklopi počitek", "Turn rest off") : L("Vklopi počitek", "Turn rest on"),
                           systemImage: "timer") { item.restOn.toggle() }
                    Divider()
                    Button(L("Odstrani vajo", "Remove exercise"), systemImage: "trash", role: .destructive, action: onRemove)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 32, height: 32)
                        .contentShape(.rect)
                }
            }
            TextField(L("Opomba, npr. sedež na 4", "Note, e.g. seat at 4"), text: $item.notes, axis: .vertical)
                .font(.subheadline)
                .lineLimit(1...3)
                .focused(focus)
            SetRows(sets: $item.sets, focus: focus)
        }
        .card(padding: Theme.space4)
    }
}

// MARK: - Library

/// Every exercise, searchable and filterable by body part. With `onPick` it picks one for a workout.
struct ExerciseLibraryView: View {
    let onPick: ((ExerciseInfo) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var category: String?

    private var results: [ExerciseInfo] {
        ExerciseLibrary.all.filter { exercise in
            (category == nil || exercise.category == category) && (query.isEmpty || exercise.matches(query))
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.space2) {
                ScrollView(.horizontal) {
                    HStack(spacing: Theme.space2) {
                        chip(L("Vse", "All"), value: nil)
                        ForEach(ExerciseLibrary.categories, id: \.self) { chip(ExerciseLibrary.title(for: $0), value: $0) }
                    }
                    .padding(.horizontal, Theme.space4)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -Theme.space4)
                .padding(.bottom, Theme.space2)

                Text(L("\(results.count) vaj", "\(results.count) exercises"))
                    .font(.stamp(12))
                    .foregroundStyle(Theme.textMuted)
                    .padding(.horizontal, Theme.space1)

                ForEach(results) { exercise in
                    if let onPick {
                        Button { onPick(exercise) } label: { row(exercise, pick: true) }
                            .buttonStyle(PressableStyle())
                    } else {
                        NavigationLink { ExerciseDetailView(exercise: exercise) } label: { row(exercise, pick: false) }
                            .buttonStyle(PressableStyle())
                    }
                }

                Text(ExerciseInfo.attribution)
                    .font(.caption2)
                    .foregroundStyle(Theme.textMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, Theme.space4)
            }
            .padding(.horizontal, Theme.space4)
            .padding(.bottom, Theme.space8)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Theme.base)
        .searchable(text: $query, prompt: L("Išči vajo, mišico ali opremo", "Search exercise, muscle or equipment"))
        .navigationTitle(onPick == nil ? L("Knjižnica vaj", "Exercise library") : L("Dodaj vajo", "Add exercise"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { dismiss() }
            }
        }
        .haptic(trigger: category)
    }

    private func chip(_ title: String, value: String?) -> some View {
        let selected = category == value
        return Button {
            withAnimation(Theme.quick) { category = value }
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(selected ? Theme.onAccent : Theme.textPrimary)
                .padding(.horizontal, Theme.space3)
                .padding(.vertical, Theme.space2)
                .background(selected ? Theme.accent : Color.primary.opacity(0.06), in: .capsule)
        }
        .buttonStyle(.plain)
    }

    private func row(_ exercise: ExerciseInfo, pick: Bool) -> some View {
        HStack(spacing: Theme.space3) {
            ExerciseMediaView(exercise: exercise)
                .frame(width: 52, height: 52)
                .clipShape(.rect(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name.capitalized)
                    .font(.body)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text("\(exercise.target.capitalized) · \(exercise.equipment)")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
            Image(systemName: pick ? "plus.circle" : "chevron.right")
                .foregroundStyle(pick ? Theme.accent : Theme.textMuted)
        }
        .padding(Theme.space2)
        .surface(cornerRadius: Theme.rowRadius)
        .contentShape(.rect(cornerRadius: Theme.rowRadius))
    }
}

// MARK: - Exercise detail

/// The animation, how to do it, and your own history and best set for it.
struct ExerciseDetailView: View {
    let exercise: ExerciseInfo
    @Query private var entries: [WorkoutEntry]

    init(exercise: ExerciseInfo) {
        self.exercise = exercise
        let id = exercise.id
        _entries = Query(filter: #Predicate<WorkoutEntry> { $0.exerciseID == id })
    }

    private var history: [WorkoutEntry] {
        entries.filter { $0.workout != nil }.sorted { ($0.workout?.date ?? .distantPast) > ($1.workout?.date ?? .distantPast) }
    }

    private var bestWeight: Double { history.flatMap(\.sets).map(\.weight).max() ?? 0 }

    /// Heaviest set per session, oldest first.
    private var progress: [(date: Date, weight: Double)] {
        history.reversed().compactMap { entry in
            guard let date = entry.workout?.date, let top = entry.sets.map(\.weight).max(), top > 0 else { return nil }
            return (date, top)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.space4) {
                VStack(spacing: Theme.space1) {
                    ExerciseMediaView(exercise: exercise, animated: true)
                        .clipShape(.rect(cornerRadius: Theme.cardRadius, style: .continuous))
                    Text(ExerciseInfo.attribution)
                        .font(.caption2)
                        .foregroundStyle(Theme.textMuted)
                }

                Text(exercise.name.capitalized)
                    .font(.figure(26))
                    .foregroundStyle(Theme.textPrimary)

                TagRow(tags: [ExerciseLibrary.title(for: exercise.category), exercise.target, exercise.equipment] + exercise.secondary)

                if !history.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.space3) {
                        HStack {
                            MetaLabel(L("Tvoja zgodovina", "Your history"))
                            Spacer()
                            if bestWeight > 0 {
                                Text(L("Rekord \(bestWeight.formatted()) kg", "Best \(bestWeight.formatted()) kg"))
                                    .font(.stamp(13))
                                    .foregroundStyle(Theme.accent)
                            }
                        }
                        if progress.count >= 2 {
                            Chart(progress, id: \.date) { point in
                                LineMark(x: .value(L("Datum", "Date"), point.date), y: .value("kg", point.weight))
                                    .interpolationMethod(.catmullRom)
                                PointMark(x: .value(L("Datum", "Date"), point.date), y: .value("kg", point.weight))
                            }
                            .foregroundStyle(Theme.accent)
                            .frame(height: 140)
                        }
                        ForEach(history.prefix(10)) { entry in
                            HStack {
                                Text(entry.workout?.date.formatted(.dateTime.day().month(.abbreviated).locale(Loc.locale)) ?? "")
                                    .font(.stamp(13))
                                    .foregroundStyle(Theme.textSecondary)
                                    .frame(width: 70, alignment: .leading)
                                Text(entry.summary)
                                    .font(.body)
                                    .foregroundStyle(Theme.textPrimary)
                                Spacer()
                            }
                        }
                    }
                    .card()
                }

                if !exercise.steps.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.space3) {
                        MetaLabel(L("Izvedba", "How to"))
                        ForEach(Array(exercise.steps.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .firstTextBaseline, spacing: Theme.space3) {
                                Text("\(index + 1)")
                                    .font(.stamp(13))
                                    .foregroundStyle(Theme.accent)
                                Text(step)
                                    .font(.body)
                                    .foregroundStyle(Theme.textPrimary)
                            }
                        }
                    }
                    .card()
                }
            }
            .padding(.horizontal, Theme.space4)
            .padding(.bottom, Theme.space8)
        }
        .background(Theme.base)
        .navigationTitle(exercise.name.capitalized)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
