import SwiftData
import SwiftUI

// Home after Nixtio's "Healthcare Wearable" shot: a day strip, one huge centred figure,
// small icon cards, two-up daily updates and a pixel-grid of activity, on the dark green glass
// of the reference. Built only from this app's own tabs.

struct HomeScreen: View {
    let open: (AppTab) -> Void

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TaskItem.date) private var tasks: [TaskItem]
    @Query private var sessions: [WorkSession]
    @Query private var habits: [Habit]
    @Query(sort: \MindItem.createdAt, order: .reverse) private var mindItems: [MindItem]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @AppStorage(WorkTimer.currencyKey) private var currency: String = WorkTimer.defaultCurrency
    @State private var period: Period = .today
    @State private var showingSettings = false
    @State private var editing: TaskItem?
    @State private var openItem: MindItem?
    @State private var newTitle = ""
    @State private var added = 0
    @State private var recentlyDone: Set<PersistentIdentifier> = []
    @FocusState private var addFocused: Bool

    private enum Period: Hashable { case today, week }

    private var calendar: Calendar { Loc.calendar }
    private var focus: FocusTimer { FocusTimer.shared }

    var body: some View {
        NavigationStack {
            ScrollView {
                ArrangeableStack(tab: .home, sections: [
                    ArrangeSection("days", L("Dnevi", "Days")) { dayStrip },
                    ArrangeSection("hero", L("Pozdrav in številka", "Greeting and figure")) { hero },
                    ArrangeSection("summary", L("Fokus in zaslužek", "Focus and earnings")) {
                        HStack(spacing: Theme.space3) {
                            smallCard(icon: "timer", title: L("Fokus", "Focus"), value: focusText) { open(.focus) }
                            smallCard(icon: "eurosign", title: L("Zaslužek", "Earned"), value: Money.format(periodEarnings, code: currency)) { open(.earnings) }
                        }
                    },
                    ArrangeSection("daily", L("Dnevni pregled", "Daily updates")) {
                        VStack(alignment: .leading, spacing: Theme.space3) {
                            sectionTitle(L("Dnevni pregled", "Daily updates"))
                            HStack(alignment: .top, spacing: Theme.space3) {
                                habitCard
                                gymCard
                            }
                        }
                    },
                    ArrangeSection("schedule", L("Urnik za danes", "Today's schedule")) { scheduleCard },
                    ArrangeSection("tasks", L("Taski za danes", "Tasks for today")) { tasksCard },
                    ArrangeSection("mind", L("Shranjeno", "Saved")) { mindSection },
                    ArrangeSection("activity", L("Aktivnost", "Activity")) { activityCard },
                ])
                .padding(.horizontal, Theme.space4)
                .padding(.bottom, Theme.space8)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .background { ScreenBackground() }
            .navigationTitle(L("Domov", "Home"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L("Nastavitve", "Settings"), systemImage: "gearshape") { showingSettings = true }
                        .tint(Theme.textPrimary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L("Koledar", "Calendar"), systemImage: "calendar") { open(.calendar) }
                        .tint(Theme.textPrimary)
                }
            }
            .arrangeable(.home)
            .safeAreaInset(edge: .bottom) {
                inputBar
                    .padding(.horizontal, Theme.space4)
                    .padding(.bottom, Theme.space2)
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
            .sheet(item: $editing) { task in TaskEditorView(task: task, defaultDate: task.date) }
            .sheet(item: $openItem) { item in MindItemView(item: item) }
            .haptic(trigger: period)
            .haptic(.impact(weight: .light), trigger: added)
        }
    }

    // MARK: - Day strip

    private var dayStrip: some View {
        let days = (-3...3).compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: .now)) }
        return HStack(alignment: .bottom, spacing: 0) {
            ForEach(days, id: \.self) { day in
                let isToday = calendar.isDateInToday(day)
                let distance = abs(calendar.dateComponents([.day], from: calendar.startOfDay(for: .now), to: day).day ?? 0)
                VStack(spacing: 2) {
                    Text(day.formatted(.dateTime.weekday(.abbreviated).locale(Loc.locale)).capitalizedFirst)
                        .font(.caption)
                    Text(day.formatted(.dateTime.day()))
                        .font(.figure(isToday ? 22 : 18, weight: isToday ? .semibold : .regular))
                }
                .foregroundStyle(isToday ? Theme.textPrimary : Theme.textMuted)
                .opacity(1 - Double(distance) * 0.18)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.top, Theme.space2)
        .contentShape(.rect)
        .onTapGesture { open(.calendar) }
    }

    // MARK: - Hero

    private var hero: some View {
        VStack(spacing: Theme.space4) {
            VStack(spacing: Theme.space2) {
                HStack(spacing: 6) {
                    Text(greeting)
                    Image(systemName: greetingIcon).foregroundStyle(Color(hex: 0xF2C14E))
                }
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                Text("\(L("Kako ti gre", "How is your")) \(Text(L("danes", "day")).italic())?")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.center)
            }
            periodPicker
            VStack(spacing: 0) {
                Text("\(periodDone)")
                    .font(.figure(76, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .counting(periodDone)
                Text(L("opravljenih taskov od \(periodTasks.count)", "tasks done of \(periodTasks.count)"))
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
            .onTapGesture { open(.tasks) }
        }
        .frame(maxWidth: .infinity)
    }

    /// The reference's glass segmented pill.
    private var periodPicker: some View {
        HStack(spacing: 4) {
            segment(L("Danes", "Today"), .today)
            segment(L("Teden", "Week"), .week)
        }
        .padding(4)
        .glassEffect(.regular, in: .capsule)
        .overlay(Capsule().strokeBorder(Theme.rim, lineWidth: 1).allowsHitTesting(false))
    }

    private func segment(_ title: String, _ value: Period) -> some View {
        let selected = period == value
        return Button {
            withAnimation(Theme.quick) { period = value }
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(selected ? Theme.textPrimary : Theme.textSecondary)
                .padding(.horizontal, Theme.space4)
                .frame(height: 34)
                .background {
                    if selected { Capsule().fill(Theme.textPrimary.opacity(0.14)) }
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Small cards

    private func smallCard(icon: String, title: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: Theme.space2) {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 36, height: 36)
                    .overlay(Circle().strokeBorder(Theme.rim, lineWidth: 1))
                Text(title)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                Text(value)
                    .font(.figure(20, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .counting(value)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Theme.space4)
            .padding(.horizontal, Theme.space3)
            .surface()
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: - Daily updates

    private var habitCard: some View {
        let best = habits.max { $0.days() < $1.days() }
        return updateCard(tab: .habits, title: L("Navade", "Habits"),
                          badge: best.map { L("\(Int($0.moneySaved())) €", "€\(Int($0.moneySaved()))") }) {
            if let best {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    let p = StreakFormat.parts(best.elapsed(at: context.date))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text("\(p.days)").font(.figure(30, weight: .semibold))
                            Text("d").font(.stamp(12)).foregroundStyle(Theme.textMuted)
                            Text("\(p.hours)").font(.figure(20)).padding(.leading, 4)
                            Text("h").font(.stamp(12)).foregroundStyle(Theme.textMuted)
                        }
                        .foregroundStyle(Theme.textPrimary)
                        Text(L("brez: \(best.name)", "without \(best.name)"))
                            .font(.footnote)
                            .foregroundStyle(Theme.textMuted)
                            .lineLimit(1)
                    }
                }
                // One dot per day of the last two weeks: lit while the streak holds.
                let streak = Int(best.days())
                HStack(spacing: 3) {
                    ForEach(0..<14, id: \.self) { i in
                        Capsule()
                            .fill(13 - i < streak ? best.color : Theme.textPrimary.opacity(0.10))
                            .frame(maxWidth: .infinity)
                            .frame(height: 14)
                    }
                }
            } else {
                quiet(L("Dodaj navado", "Add a habit"))
            }
        }
    }

    private var gymCard: some View {
        let week = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekInterval.start) }
        let trained = Set(workouts.filter { $0.finishedAt != nil }.map { calendar.startOfDay(for: $0.date) })
        let count = week.filter { trained.contains($0) }.count
        return updateCard(tab: .training, title: L("Fitnes", "Gym"), badge: L("ta teden", "this week")) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(count)").font(.figure(30, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                Text("×").font(.stamp(12)).foregroundStyle(Theme.textMuted)
            }
            Text(L("zadnjič \(lastWorkoutText)", "last \(lastWorkoutText)"))
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
                .lineLimit(1)
            HStack(spacing: 3) {
                ForEach(week, id: \.self) { day in
                    VStack(spacing: 3) {
                        Capsule()
                            .fill(trained.contains(day) ? Theme.accent : Theme.textPrimary.opacity(0.10))
                            .frame(height: 14)
                        Text(day.formatted(.dateTime.weekday(.narrow).locale(Loc.locale)))
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(calendar.isDateInToday(day) ? Theme.textPrimary : Theme.textMuted)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func updateCard(tab: AppTab, title: String, badge: String?, @ViewBuilder content: () -> some View) -> some View {
        Button { open(tab) } label: {
            VStack(alignment: .leading, spacing: Theme.space2) {
                HStack {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    if let badge {
                        Text(badge)
                            .font(.stamp(11))
                            .foregroundStyle(Theme.textMuted)
                    }
                }
                content()
            }
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .padding(Theme.space4)
            .surface()
        }
        .buttonStyle(PressableStyle())
    }

    private var scheduleCard: some View {
        let timed = todayTasks.filter { $0.hasTime && !$0.isDone }
        return wideCard(tab: .calendar, title: L("Urnik za danes", "Today's schedule")) {
            if timed.isEmpty {
                quiet(L("Danes nimaš ničesar z uro", "Nothing with a time today"))
            } else {
                ForEach(Array(timed.prefix(4).enumerated()), id: \.element.persistentModelID) { index, task in
                    Button { editing = task } label: {
                        HStack(spacing: Theme.space3) {
                            Text(task.date, format: .dateTime.hour().minute())
                                .font(.stamp(15, weight: index == 0 ? .medium : .regular))
                                .foregroundStyle(index == 0 ? Theme.textPrimary : Theme.textSecondary)
                                .frame(width: 52, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(task.title)
                                    .font(.body.weight(index == 0 ? .semibold : .regular))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(1)
                                Text(index == 0 ? "\(relative(task.date)) · \(task.durationMinutes) min" : "\(task.durationMinutes) min")
                                    .font(.footnote)
                                    .foregroundStyle(index == 0 ? Theme.accent : Theme.textMuted)
                            }
                            Spacer(minLength: 0)
                            Circle().fill(task.markColor).frame(width: 8, height: 8)
                        }
                        .padding(.vertical, Theme.space1)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var tasksCard: some View {
        let open = todayTasks.filter { !$0.isDone || recentlyDone.contains($0.persistentModelID) }
        let overdue = tasks.filter { !$0.isDone && $0.date < calendar.startOfDay(for: .now) }
        return wideCard(tab: .tasks, title: L("Taski za danes", "Tasks for today"),
                        badge: overdue.isEmpty ? nil : L("\(overdue.count) zamujenih", "\(overdue.count) overdue")) {
            if open.isEmpty {
                quiet(todayTasks.isEmpty ? L("Za danes ni taskov", "No tasks for today") : L("Vse za danes je opravljeno", "Everything for today is done"))
            } else {
                ForEach(open.prefix(4)) { task in
                    HStack(spacing: Theme.space3) {
                        Button { tick(task) } label: {
                            CheckCircle(done: task.isDone, color: task.markColor)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                        .haptic(.success, trigger: task.isDone)
                        Button { editing = task } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(task.title)
                                    .font(.body)
                                    .foregroundStyle(task.isDone ? Theme.textMuted : Theme.textPrimary)
                                    .strikethrough(task.isDone, color: Theme.textMuted)
                                    .lineLimit(1)
                                Text(task.hasTime ? task.date.formatted(.dateTime.hour().minute()) : L("brez ure", "no time"))
                                    .font(.footnote)
                                    .foregroundStyle(Theme.textMuted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 2)
                    .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .trailing).combined(with: .opacity)))
                }
            }
        }
    }

    private func wideCard(tab: AppTab, title: String, badge: String? = nil, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Theme.space3) {
            Button { open(tab) } label: {
                HStack {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    if let badge {
                        Text(badge).font(.stamp(11)).foregroundStyle(Theme.negative)
                    }
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.textMuted)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            content()
        }
        .padding(Theme.space4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface()
    }

    // MARK: - Mind

    private var mindSection: some View {
        VStack(alignment: .leading, spacing: Theme.space3) {
            sectionTitle(L("Shranjeno", "Saved"), tab: .mind)
            if mindItems.isEmpty {
                quiet(L("Shrani povezavo, zapisek ali posnetek", "Save a link, a note or a screenshot"))
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: Theme.space3) {
                        ForEach(mindItems) { item in
                            Button { openItem = item } label: { mindCard(item) }
                                .buttonStyle(PressableStyle())
                        }
                    }
                    .padding(.horizontal, Theme.space4)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -Theme.space4)
            }
        }
    }

    private func mindCard(_ item: MindItem) -> some View {
        VStack(alignment: .leading, spacing: Theme.space2) {
            if item.imageData != nil {
                MindImage(data: item.imageData)
                    .frame(width: 140, height: 84)
                    .clipShape(.rect(cornerRadius: Theme.rowRadius - 8, style: .continuous))
            } else {
                Image(systemName: item.kind == .link ? "link" : item.kind == .image ? "photo" : "note.text")
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 36, height: 36)
                    .overlay(Circle().strokeBorder(Theme.rim, lineWidth: 1))
                Spacer(minLength: 0)
            }
            Text(item.title.isEmpty ? item.host : item.title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(item.kind == .link ? item.host : (item.space?.name ?? ""))
                .font(.stamp(11))
                .foregroundStyle(Theme.textMuted)
                .lineLimit(1)
        }
        .padding(Theme.space3)
        .frame(width: 164, height: 168, alignment: .topLeading)
        .surface(cornerRadius: Theme.rowRadius)
    }

    // MARK: - Activity grid (the reference's pixel chart)

    /// Tasks done per day for the last 12 weeks: one square per day, brighter the more you did.
    private var activityCard: some View {
        let weeks = 12
        let start = calendar.date(byAdding: .day, value: -(weeks * 7 - 1), to: calendar.startOfDay(for: .now)) ?? .now
        var counts: [Date: Int] = [:]
        for task in tasks where task.isDone && task.date >= start {
            counts[calendar.startOfDay(for: task.date), default: 0] += 1
        }
        let peak = max(counts.values.max() ?? 1, 1)
        let total = counts.values.reduce(0, +)
        return VStack(alignment: .leading, spacing: Theme.space3) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(total)")
                        .font(.figure(34, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(L("opravljenih v 12 tednih", "done in 12 weeks"))
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Text(L("Aktivnost", "Activity")).font(.subheadline.weight(.medium)).foregroundStyle(Theme.textPrimary)
            }
            HStack(spacing: 4) {
                ForEach(0..<weeks, id: \.self) { week in
                    VStack(spacing: 4) {
                        ForEach(0..<7, id: \.self) { weekday in
                            let day = calendar.date(byAdding: .day, value: week * 7 + weekday, to: start) ?? start
                            let count = counts[day] ?? 0
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(day > .now ? Color.clear
                                      : count == 0 ? Theme.textPrimary.opacity(0.07)
                                      : Theme.accent.opacity(0.25 + 0.75 * Double(count) / Double(peak)))
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
        }
        .padding(Theme.space4)
        .surface()
        .onTapGesture { open(.tasks) }
    }

    // MARK: - Input bar (the reference's "Ask anything" pill)

    private var inputBar: some View {
        HStack(spacing: Theme.space2) {
            HStack(spacing: Theme.space2) {
                Button { addFocused = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 40, height: 40)
                        .overlay(Circle().strokeBorder(Theme.rim, lineWidth: 1))
                }
                .buttonStyle(.plain)
                TextField(L("Nov task za danes…", "New task for today…"), text: $newTitle)
                    .focused($addFocused)
                    .submitLabel(.done)
                    .onSubmit(add)
            }
            .padding(.horizontal, Theme.space2)
            .frame(height: 56)
            .glassEffect(.regular, in: .capsule)
            .overlay(Capsule().strokeBorder(Theme.rim, lineWidth: 1).allowsHitTesting(false))

            Button(action: add) {
                Image(systemName: "paperplane")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(newTitle.isEmpty ? Theme.textMuted : Theme.textPrimary)
                    .frame(width: 56, height: 56)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.tint(newTitle.isEmpty ? .clear : Theme.glow.opacity(0.6)).interactive(), in: .circle)
            .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel(L("Dodaj task", "Add task"))
        }
    }

    /// Ticks a task; a finished one stays a moment so you see it done, then slides away.
    private func tick(_ task: TaskItem) {
        withAnimation(Theme.quick) { task.isDone.toggle() }
        TaskReminders.sync(task)
        guard task.isDone else { return }
        let id = task.persistentModelID
        recentlyDone.insert(id)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(900 / Appearance.shared.motionSpeed)))
            _ = withAnimation(Theme.animation) { recentlyDone.remove(id) }
        }
    }

    private func add() {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        withAnimation(Theme.animation) {
            modelContext.insert(TaskItem(title: title, date: calendar.startOfDay(for: .now)))
        }
        newTitle = ""
        added += 1
    }

    // MARK: - Bits

    private func sectionTitle(_ title: String, tab: AppTab? = nil) -> some View {
        HStack {
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            if let tab {
                Button { open(tab) } label: {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 32, height: 32)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func quiet(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(Theme.textMuted).lineLimit(2)
    }

    private func relative(_ date: Date) -> String {
        date.formatted(.relative(presentation: .named).locale(Loc.locale))
    }

    // MARK: - Data

    private var greeting: String {
        switch calendar.component(.hour, from: .now) {
        case 5..<12: L("Dobro jutro", "Good morning")
        case 12..<18: L("Dober dan", "Good afternoon")
        default: L("Dober večer", "Good evening")
        }
    }

    private var greetingIcon: String {
        (6..<19).contains(calendar.component(.hour, from: .now)) ? "sun.max" : "moon.stars"
    }

    private var weekInterval: DateInterval {
        calendar.dateInterval(of: .weekOfYear, for: .now) ?? DateInterval(start: .now, duration: 0)
    }

    private var todayTasks: [TaskItem] { tasks.filter { calendar.isDateInToday($0.date) } }

    private var periodTasks: [TaskItem] {
        period == .today ? todayTasks : tasks.filter { weekInterval.contains($0.date) }
    }

    private var periodDone: Int { periodTasks.filter(\.isDone).count }

    private var periodEarnings: Double {
        sessions.filter { period == .today ? calendar.isDateInToday($0.start) : weekInterval.contains($0.start) }
            .reduce(0) { $0 + $1.earnings }
    }

    private var focusText: String {
        // The focus timer only keeps today's count.
        "\(focus.todayCount * focus.focusMinutes) min"
    }

    private var lastWorkoutText: String {
        workouts.first { $0.finishedAt != nil }.map { relative($0.date) } ?? "—"
    }
}
