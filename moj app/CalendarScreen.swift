import SwiftData
import SwiftUI

/// The calendar tab, Fantastical style: an endless day ribbon you flick through on top,
/// and below it the day's timetable as pages that follow the ribbon (and move it when swiped).
struct CalendarScreen: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TaskItem.date) private var allTasks: [TaskItem]

    /// The day centred in the ribbon. The ribbon updates it as it moves; setting it glides the ribbon there.
    @State private var ribbonDay = CalendarScreen.epoch

    /// The day the pages and the add field are about.
    /// The days in the list, grown at either end as you scroll towards it.
    @State private var days: [Date] = CalendarScreen.window(around: CalendarScreen.epoch)
    /// The day at the top of the list; the ribbon follows it.
    @State private var topDay: Date? = CalendarScreen.epoch
    /// Set while the list glides to a day the ribbon asked for, so the days it passes don't steer the ribbon back.
    @State private var scrollingTo: Date?
    /// The side scrubber: where the drag started, how far the finger is, and the day it points at.
    @State private var scrubOrigin: Date?
    @State private var scrubOffset: CGFloat = 0
    @State private var scrubDay: Date?
    @State private var scrubGrabs = 0

    @State private var showingMonth = false
    @State private var monthStep = 1
    @State private var editing: TaskItem?
    @State private var showingSettings = false
    @State private var newTitle = ""
    @State private var newReminder: ReminderOption = .none
    /// Set by tapping an hour on the timetable: the next task gets this time.
    @State private var pendingTime: Date?
    @State private var addedCount = 0
    @State private var jumped = 0
    @State private var dropped = 0
    @State private var timelineDragging = false
    @FocusState private var addFocused: Bool

    private var calendar: Calendar { Loc.calendar }

    static let epoch = Loc.calendar.startOfDay(for: .now)

    static func window(around day: Date) -> [Date] {
        (-120...120).compactMap { Loc.calendar.date(byAdding: .day, value: $0, to: day) }
    }

    /// Re-centres the list only when a day is missing or close to an end, and only at moments
    /// that jump anyway, so the list never shifts under a moving finger.
    private func ensureWindow(around date: Date) {
        if let i = days.firstIndex(of: date), i >= 30, i < days.count - 30 { return }
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { days = Self.window(around: date) }
    }

    /// The day the add field and the toolbar are about.
    private var pageDay: Date { topDay ?? ribbonDay }

    private func day(_ index: Int) -> Date {
        calendar.date(byAdding: .day, value: index, to: Self.epoch) ?? Self.epoch
    }

    private func index(of date: Date) -> Int {
        calendar.dateComponents([.day], from: Self.epoch, to: calendar.startOfDay(for: date)).day ?? 0
    }

    private var displayedMonth: Date { calendar.startOfMonth(for: ribbonDay) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                    .padding(.horizontal, Theme.space4)
                    .padding(.top, Theme.space2)
                if showingMonth {
                    calendarCard
                        .padding(.horizontal, Theme.space4)
                        .padding(.top, Theme.space3)
                        .transition(.move(edge: .top).combined(with: .opacity))
                } else {
                    DayRibbon(selection: $ribbonDay, colors: taskColorsByDay) {
                        withAnimation(Theme.animation) { showingMonth = true }
                    }
                        .padding(.top, Theme.space3)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                dayList
                    .overlay(alignment: .trailing) { scrubber }
                    .padding(.top, Theme.space2)
            }
            .background { ScreenBackground() }
            .safeAreaInset(edge: .bottom) {
                addField
                    .padding(.horizontal, Theme.space4)
                    .padding(.bottom, Theme.space2)
            }
            .arrangeable(.calendar, widgets: false)
            .navigationTitle(L("Koledar", "Calendar"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { toolbar }
            .sheet(isPresented: $showingSettings) { SettingsView() }
            .sheet(item: $editing) { task in TaskEditorView(task: task, defaultDate: task.date) }
            .onChange(of: ribbonDay) { old, new in
                monthStep = new > old ? 1 : -1
                guard new != topDay else { return }
                // The ribbon moved on its own (drag, tap, month, Today): bring that day to the top.
                ensureWindow(around: new)
                scrollingTo = new
                // Glide only to a neighbouring day; a long animated scroll would build every day it passes.
                // The list jumps to the day straight away; animating a scroll over a whole day of
                // timetable for every ribbon tick is what made it stutter.
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) { topDay = new }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(600))
                    if scrollingTo == new { scrollingTo = nil }
                }
            }
            .onChange(of: topDay) { _, day in
                guard let day else { return }
                if let target = scrollingTo {
                    if day == target { scrollingTo = nil }
                    return
                }
                // Scrolling the list moves the ribbon along.
                if day != ribbonDay { ribbonDay = day }
            }
            // One tick per day passing under your finger, like a watch crown.
            .haptic(trigger: ribbonDay)
            .haptic(.impact(weight: .light), trigger: showingMonth)
            .haptic(.impact(weight: .medium), trigger: jumped)
            .haptic(.impact(weight: .light), trigger: addedCount)
            .haptic(.success, trigger: allDone)
            .haptic(.success, trigger: dropped)
            .haptic(.impact(weight: .light), trigger: pendingTime)
            .haptic(.impact(weight: .medium), trigger: scrubGrabs)
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarLeading) {
            Button(L("Nastavitve", "Settings"), systemImage: "gearshape") { showingSettings = true }
                .tint(Theme.textPrimary)
        }
        if !calendar.isDateInToday(pageDay) {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("Danes", "Today")) {
                    jumped += 1
                    select(.now)
                }
                .tint(Theme.accent)
            }
        }
    }

    // MARK: - Header and month

    /// Month and year of the day in the ribbon; tapping it (or pulling the ribbon down) opens the whole month.
    private var header: some View {
        HStack(alignment: .center) {
            Button {
                withAnimation(Theme.animation) { showingMonth.toggle() }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: Theme.space2) {
                    Text(displayedMonth.formatted(.dateTime.month(.wide).locale(Loc.locale)).capitalizedFirst)
                        .font(.figure(28))
                        .foregroundStyle(Theme.textPrimary)
                    Text(displayedMonth.formatted(.dateTime.year().locale(Loc.locale)))
                        .font(.stamp(13))
                        .foregroundStyle(Theme.textSecondary)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .rotationEffect(.degrees(showingMonth ? 180 : 0))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showingMonth ? L("Skrij mesec", "Hide month") : L("Pokaži mesec", "Show month"))

            Spacer()

            if showingMonth {
                GlassEffectContainer(spacing: Theme.space2) {
                    HStack(spacing: Theme.space2) {
                        monthButton(L("Prejšnji mesec", "Previous month"), icon: "chevron.left", by: -1)
                        monthButton(L("Naslednji mesec", "Next month"), icon: "chevron.right", by: 1)
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
        }
    }

    private func monthButton(_ title: String, icon: String, by value: Int) -> some View {
        Button { changeMonth(by: value) } label: {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 24, height: 24)
        }
        .appButton(.secondary, circle: true)
        .buttonBorderShape(.circle)
        .accessibilityLabel(title)
    }

    private var calendarCard: some View {
        MonthCalendarView(
            month: displayedMonth,
            selectedDate: Binding(get: { pageDay }, set: { select($0) }),
            taskColors: taskColorsByDay
        )
        .id(displayedMonth)
        .transition(.push(from: monthStep > 0 ? .trailing : .leading))
        .card(padding: Theme.space3)
        .clipped()
        .gesture(monthSwipe)
    }

    /// Sideways changes the month, upwards folds it back into the ribbon.
    private var monthSwipe: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                let dx = value.translation.width, dy = value.translation.height
                if abs(dx) > abs(dy), abs(dx) > 50 {
                    changeMonth(by: dx < 0 ? 1 : -1)
                } else if dy < -40 {
                    withAnimation(Theme.animation) { showingMonth = false }
                }
            }
    }

    // MARK: - Endless day list

    /// Today, then tomorrow under it, and so on, each with its own timetable; it never runs out either way.
    private var dayList: some View {
        let byDay = tasksByDay
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(days, id: \.self) { date in
                        daySection(date, tasks: byDay[date] ?? [])
                            .id(date)
                    }
                }
                .scrollTargetLayout()
                .padding(.bottom, Theme.space8)
            }
            .scrollIndicators(.hidden)
            .scrollPosition(id: $topDay, anchor: .top)
            .scrollDisabled(timelineDragging)
            .onScrollPhaseChange { _, phase in
                // Far into the list? Re-centre once the scrolling has stopped.
                if phase == .idle, let topDay { ensureWindow(around: topDay) }
            }
            .scrollDismissesKeyboard(.immediately)
            .onAppear {
                // Open on today at the current hour.
                let hour = max(calendar.component(.hour, from: .now) - 1, 0)
                proxy.scrollTo(HourID(day: Self.epoch, hour: hour), anchor: .top)
            }
        }
    }

    // MARK: - Fast scrubber

    /// A grip on the right edge: hold and drag to fly through days. The further you pull, the faster
    /// it goes; a bubble shows the day you'll land on, and the ribbon ticks along.
    private var scrubber: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let active = scrubOrigin != nil
            let thumbY = min(max(h / 2 + scrubOffset, 30), h - 30)
            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(Theme.textMuted.opacity(active ? 0.30 : 0.14))
                    .frame(width: 3, height: max(h - 40, 0))
                    .position(x: geo.size.width - 6, y: h / 2)
                Capsule()
                    .fill(active ? Theme.accent : Theme.textMuted.opacity(0.6))
                    .frame(width: active ? 7 : 5, height: active ? 44 : 36)
                    .position(x: geo.size.width - 6, y: thumbY)
                if let scrubDay {
                    scrubBubble(scrubDay)
                        .fixedSize()
                        .position(x: geo.size.width - 30, y: thumbY)
                        .offset(x: -70)
                        .allowsHitTesting(false)
                        .transition(.scale(scale: 0.8, anchor: .trailing).combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.2), value: active)
            .animation(.linear(duration: 0.06), value: thumbY)
        }
        .frame(width: 26)
        .contentShape(.rect)
        .gesture(scrubGesture)
        .accessibilityLabel(L("Hitro drsenje po dnevih", "Fast scroll through days"))
    }

    private func scrubBubble(_ date: Date) -> some View {
        let distance = index(of: date) - index(of: .now)
        return VStack(alignment: .trailing, spacing: 1) {
            Text(date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Loc.locale)))
                .font(.figure(17, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text(distance == 0 ? L("danes", "today")
                 : distance > 0 ? L("čez \(distance) d", "in \(distance) d")
                 : L("pred \(-distance) d", "\(-distance) d ago"))
                .font(.stamp(11))
                .foregroundStyle(Theme.accent)
        }
        .padding(.horizontal, Theme.space3)
        .padding(.vertical, Theme.space2)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
    }

    private var scrubGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if scrubOrigin == nil {
                    scrubOrigin = pageDay
                    scrubGrabs += 1
                }
                scrubOffset = value.translation.height
                // About one day per 24 points near the middle, speeding up gently the further you pull.
                let d = Double(value.translation.height / 24)
                let steps = Int(d + d * abs(d) / 20)
                guard let origin = scrubOrigin,
                      let target = calendar.date(byAdding: .day, value: steps, to: origin) else { return }
                withAnimation(.snappy(duration: 0.15)) { if scrubDay == nil { scrubDay = target } }
                if target != scrubDay || topDay != target {
                    scrubDay = target
                    jumpList(to: target)
                }
            }
            .onEnded { _ in
                scrubOrigin = nil
                withAnimation(.snappy(duration: 0.25)) {
                    scrubOffset = 0
                    scrubDay = nil
                }
            }
    }

    /// Puts a day at the top of the list straight away (no glide), growing the list if needed.
    private func jumpList(to date: Date) {
        ensureWindow(around: date)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { topDay = date }
    }

    private func daySection(_ date: Date, tasks: [TaskItem]) -> some View {
        let sorted = sortedTasks(tasks)
        let untimed = sorted.filter { !$0.hasTime }
        let timed = sorted.filter(\.hasTime)
        let isToday = calendar.isDateInToday(date)
        let pending = pendingTime.flatMap { calendar.isDate($0, inSameDayAs: date) ? $0 : nil }
        return VStack(alignment: .leading, spacing: Theme.space2) {
            Rectangle()
                .fill(Theme.textMuted.opacity(0.25))
                .frame(height: 1)
                .padding(.bottom, Theme.space3)
            daySummary(date, tasks: sorted)
                .padding(.bottom, Theme.space1)
            if isToday && !overdueTasks.isEmpty {
                overdueCard
            }
            if !untimed.isEmpty {
                HStack {
                    MetaLabel(isToday ? L("Taski za danes", "Tasks for today") : L("Taski za ta dan", "Tasks for this day"))
                    Spacer()
                    Text(L("pridrži in povleci na uro", "hold and drag onto a time"))
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                }
                .padding(.horizontal, Theme.space1)
                ForEach(untimed) { task in
                    row(task)
                        .draggable(task.dragID) {
                            Text(task.title)
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, Theme.space3)
                                .padding(.vertical, Theme.space2)
                                .background(task.color.opacity(0.25), in: .rect(cornerRadius: 8))
                        }
                }
            }
            DayTimeline(day: date, tasks: timed, isDragging: $timelineDragging,
                        pending: pending,
                        onEdit: { editing = $0 },
                        onTapTime: { time in
                            withAnimation(Theme.quick) { pendingTime = time }
                            addFocused = true
                        },
                        onDrop: { id, time in place(id, at: time) })
                .padding(.top, Theme.space3)
        }
        .padding(.horizontal, Theme.space4)
        .padding(.top, Theme.space4)
        .padding(.bottom, Theme.space6)
    }


    private func daySummary(_ day: Date, tasks: [TaskItem]) -> some View {
        let done = tasks.filter(\.isDone).count
        let progress = tasks.isEmpty ? 0 : Double(done) / Double(tasks.count)
        return VStack(alignment: .leading, spacing: Theme.space2) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.space2) {
                Text(calendar.isDateInToday(day) ? L("Danes", "Today")
                     : calendar.isDateInTomorrow(day) ? L("Jutri", "Tomorrow")
                     : calendar.isDateInYesterday(day) ? L("Včeraj", "Yesterday")
                     : day.formatted(.dateTime.weekday(.wide).locale(Loc.locale)).capitalizedFirst)
                    .font(.figure(24, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(day.formatted(.dateTime.day().month(.wide).year().locale(Loc.locale)))
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                if !tasks.isEmpty {
                    Text(done == tasks.count ? L("vse opravljeno", "all done") : "\(done)/\(tasks.count)")
                        .font(.stamp(13))
                        .foregroundStyle(done == tasks.count ? Theme.accent : Theme.textSecondary)
                }
            }
            if !tasks.isEmpty {
                ProgressBar(progress: progress)
            }
        }
        .padding(.horizontal, Theme.space1)
    }

    private func row(_ task: TaskItem) -> some View {
        TaskRow(task: task) { editing = task }
            .contextMenu {
                Button(L("Uredi", "Edit"), systemImage: "pencil") { editing = task }
                Button(task.isDone ? L("Označi kot neopravljeno", "Mark as not done") : L("Označi kot opravljeno", "Mark as done"),
                       systemImage: task.isDone ? "arrow.uturn.backward" : "checkmark") {
                    withAnimation(Theme.animation) { task.isDone.toggle() }
                    TaskReminders.sync(task)
                }
                reminderMenu(for: task)
                Button(L("Prestavi na jutri", "Move to tomorrow"), systemImage: "arrow.right") { move(task, byDays: 1) }
                Button(L("Izbriši", "Delete"), systemImage: "trash", role: .destructive) {
                    TaskReminders.cancel(task)
                    withAnimation(Theme.animation) { modelContext.delete(task) }
                }
            }
            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
    }

    private func reminderMenu(for task: TaskItem) -> some View {
        Menu {
            ForEach(ReminderOption.options(hasTime: task.hasTime), id: \.self) { option in
                Button {
                    task.reminderMinutes = option.minutes
                    Task {
                        if option != .none { _ = await TaskReminders.requestAuthorization() }
                        TaskReminders.sync(task)
                    }
                } label: {
                    if ReminderOption(minutes: task.reminderMinutes) == option {
                        Label(option.label(hasTime: task.hasTime), systemImage: "checkmark")
                    } else {
                        Text(option.label(hasTime: task.hasTime))
                    }
                }
            }
        } label: {
            Label(L("Opomnik", "Reminder"), systemImage: task.reminderMinutes == nil ? "bell" : "bell.fill")
        }
    }

    /// Unfinished tasks from earlier days, shown on today so nothing quietly slips away.
    private var overdueCard: some View {
        VStack(alignment: .leading, spacing: Theme.space2) {
            HStack {
                MetaLabel(L("Zamujeno \(overdueTasks.count)", "Overdue \(overdueTasks.count)"))
                Spacer()
                Button(L("Vse na danes", "All to today")) {
                    for task in overdueTasks { moveToToday(task) }
                }
                .font(.subheadline.weight(.medium))
                .tint(Theme.accent)
                .haptic(.success, trigger: overdueTasks.isEmpty)
            }
            .padding(.horizontal, Theme.space1)
            ForEach(overdueTasks) { task in
                row(task)
                    .opacity(0.75)
            }
        }
        .padding(.bottom, Theme.space2)
    }

    // MARK: - Add field

    /// Floats above the tab bar and rises with the keyboard; adds to the day on screen,
    /// at the tapped hour if there is one, with an optional reminder.
    /// After the reference: a glass pill with a + circle inside, and a round send button beside it.
    private var addField: some View {
        HStack(spacing: Theme.space2) {
            addPill
            Button(action: addTask) {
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

    private var addPill: some View {
        HStack(spacing: Theme.space2) {
            Image(systemName: "plus")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 40, height: 40)
                .overlay(Circle().strokeBorder(Theme.rim, lineWidth: 1))
            if let pendingTime {
                Button {
                    withAnimation(Theme.quick) { self.pendingTime = nil }
                } label: {
                    HStack(spacing: 4) {
                        Text(pendingTime, format: .dateTime.hour().minute())
                            .font(.stamp(13))
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, Theme.space2)
                    .padding(.vertical, 5)
                    .background(Theme.accent, in: .capsule)
                }
                .buttonStyle(.plain)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel(L("Odstrani uro", "Remove time"))
            }
            TextField(addPrompt, text: $newTitle)
                .focused($addFocused)
                .submitLabel(.done)
                .onSubmit(addTask)
            Menu {
                Picker(L("Opomnik", "Reminder"), selection: $newReminder) {
                    ForEach(ReminderOption.options(hasTime: pendingTime != nil), id: \.self) { option in
                        Text(option.label(hasTime: pendingTime != nil)).tag(option)
                    }
                }
            } label: {
                Image(systemName: newReminder == .none ? "bell" : "bell.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(newReminder == .none ? Theme.textMuted : Theme.accent)
                    .frame(width: 30, height: 30)
                    .contentShape(.rect)
            }
            .accessibilityLabel(L("Opomnik", "Reminder"))
            if !newTitle.isEmpty {
                Button(L("Več", "More"), systemImage: "slider.horizontal.3") {
                    // Save what was typed first, so the editor opens on it instead of a blank task.
                    guard let task = insertNewTask() else { return }
                    addFocused = false
                    editing = task
                }
                .labelStyle(.iconOnly)
                .tint(Theme.textSecondary)
                .accessibilityLabel(L("Odpri urejevalnik", "Open editor"))
            }
        }
        .padding(.leading, Theme.space2)
        .padding(.trailing, Theme.space2)
        .frame(minHeight: 56)
        .glassEffect(.regular, in: .capsule)
        .overlay(Capsule().strokeBorder(Theme.rim, lineWidth: 1).allowsHitTesting(false))
        .contentShape(.capsule)
        .onTapGesture { addFocused = true }
        .animation(Theme.quick, value: pendingTime)
        .onChange(of: pendingTime) { _, time in
            // Untimed tasks only offer "on the day" and "day before".
            if !ReminderOption.options(hasTime: time != nil).contains(newReminder) { newReminder = .atStart }
        }
        .onChange(of: addFocused) { _, focused in
            if !focused && newTitle.isEmpty { pendingTime = nil }
        }
        .haptic(trigger: newReminder)
    }

    private var addPrompt: String {
        if let pendingTime {
            return L("Opravilo ob \(pendingTime.formatted(.dateTime.hour().minute()))",
                     "Task at \(pendingTime.formatted(.dateTime.hour().minute()))")
        }
        if calendar.isDateInToday(pageDay) { return L("Novo opravilo za danes", "New task for today") }
        if calendar.isDateInTomorrow(pageDay) { return L("Novo opravilo za jutri", "New task for tomorrow") }
        let day = pageDay.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Loc.locale))
        return L("Novo opravilo za \(day)", "New task for \(day)")
    }

    // MARK: - Data

    private var tasksByDay: [Date: [TaskItem]] {
        Dictionary(grouping: allTasks) { calendar.startOfDay(for: $0.date) }
    }

    private var allDone: Bool {
        let tasks = allTasks.filter { calendar.isDate($0.date, inSameDayAs: pageDay) }
        return !tasks.isEmpty && tasks.allSatisfy(\.isDone)
    }

    private func sortedTasks(_ tasks: [TaskItem]) -> [TaskItem] {
        tasks.sorted { lhs, rhs in
            if lhs.isDone != rhs.isDone { return !lhs.isDone }
            if lhs.hasTime != rhs.hasTime { return lhs.hasTime }
            if lhs.hasTime { return lhs.date < rhs.date }
            return lhs.createdAt < rhs.createdAt
        }
    }

    private var overdueTasks: [TaskItem] {
        let today = calendar.startOfDay(for: .now)
        return allTasks.filter { !$0.isDone && $0.date < today }
    }

    private var taskColorsByDay: [Date: [Color]] {
        Dictionary(grouping: allTasks.filter { !$0.isDone }) { calendar.startOfDay(for: $0.date) }
            .mapValues { $0.map(\.markColor) }
    }

    // MARK: - Actions

    /// Moves the ribbon (and with it the pages) to a day: a glide if it's close, a jump if it's far.
    private func select(_ date: Date) {
        ribbonDay = calendar.startOfDay(for: date)
    }

    /// Gives an untimed task the time it was dropped at (or moves any task there).
    private func place(_ dragID: String, at time: Date) -> Bool {
        guard let task = allTasks.first(where: { $0.dragID == dragID }) else { return false }
        withAnimation(Theme.animation) {
            task.date = time
            task.hasTime = true
        }
        TaskReminders.sync(task)
        dropped += 1
        return true
    }

    @discardableResult
    private func insertNewTask() -> TaskItem? {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let task = TaskItem(title: title, date: pendingTime ?? pageDay, hasTime: pendingTime != nil,
                            reminderMinutes: newReminder.minutes)
        withAnimation(Theme.animation) { modelContext.insert(task) }
        if newReminder != .none {
            Task {
                _ = await TaskReminders.requestAuthorization()
                TaskReminders.sync(task)
            }
        }
        newTitle = ""
        newReminder = .none
        pendingTime = nil
        return task
    }

    private func addTask() {
        guard insertNewTask() != nil else { return }
        addedCount += 1
        // Return ends editing; take focus back so several tasks can be typed in a row.
        Task { @MainActor in addFocused = true }
    }

    private func move(_ task: TaskItem, byDays days: Int) {
        guard let date = calendar.date(byAdding: .day, value: days, to: task.date) else { return }
        withAnimation(Theme.animation) { task.date = date }
        TaskReminders.sync(task)
    }

    private func moveToToday(_ task: TaskItem) {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: task.date), to: calendar.startOfDay(for: .now)).day ?? 0
        move(task, byDays: days)
    }

    private func changeMonth(by value: Int) {
        guard let month = calendar.date(byAdding: .month, value: value, to: displayedMonth) else { return }
        monthStep = value
        select(calendar.isDate(month, equalTo: .now, toGranularity: .month) ? .now : month)
    }
}

// MARK: - Supporting views

/// An endless strip of days. Nothing is listed: days are drawn around a position measured in days,
/// so it never runs out. Drag it, fling it (it keeps your finger's speed) or tap a day.
private struct DayRibbon: View {
    @Binding var selection: Date
    let colors: [Date: [Color]]
    let onPullDown: () -> Void

    /// Position in days from `CalendarScreen.epoch`; fractional while moving. Lives here so a drag
    /// redraws only the strip, not the whole calendar.
    @State private var pos: Double = 0
    @State private var dragOrigin: Double?
    /// Every day a glide (or a chain of interrupted glides) passes, so the strip never has holes
    /// while the animation is still on its way.
    @State private var span: ClosedRange<Int>?
    @State private var glideID = 0
    @State private var width: CGFloat = 0

    private static let itemWidth: CGFloat = 54
    private var calendar: Calendar { Loc.calendar }
    private var liveIndex: Int { Int(pos.rounded()) }

    private func day(_ index: Int) -> Date {
        calendar.date(byAdding: .day, value: index, to: CalendarScreen.epoch) ?? CalendarScreen.epoch
    }

    private func index(of date: Date) -> Int {
        calendar.dateComponents([.day], from: CalendarScreen.epoch, to: calendar.startOfDay(for: date)).day ?? 0
    }

    var body: some View {
        let w = Self.itemWidth
        let visible = Int(width / w / 2) + 2
        let core = span ?? liveIndex...liveIndex
        let range = (min(core.lowerBound, liveIndex) - visible)...(max(core.upperBound, liveIndex) + visible)
        let lens = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack {
            strip(range, onLens: false)
            // A fixed, clear Liquid Glass lens in the middle; the days slide underneath it.
            Color.clear
                .frame(width: 48, height: 72)
                .glassEffect(.regular, in: lens)
                .allowsHitTesting(false)
            // The same strip in lens colours, cut out by the lens: whatever slides under it lights up
            // exactly as far as it is inside, so the highlight never jumps ahead of the day.
            strip(range, onLens: true)
                .mask { lens.frame(width: 48, height: 72) }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 78)
        .contentShape(.rect)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .mask {
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                   .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
        }
        .gesture(drag)
        .onAppear { pos = Double(index(of: selection)) }
        .onChange(of: liveIndex) { _, i in
            let date = day(i)
            if date != selection { selection = date }
        }
        .onChange(of: selection) { _, date in
            let target = index(of: date)
            guard target != liveIndex, dragOrigin == nil else { return }
            glide(to: target)
        }
    }

    private func strip(_ range: ClosedRange<Int>, onLens: Bool) -> some View {
        let w = Self.itemWidth
        return ZStack {
            ForEach(range, id: \.self) { i in
                let date = day(i)
                DayCell(date: date,
                        selected: onLens,
                        isToday: calendar.isDateInToday(date),
                        colors: colors[date] ?? [])
                    .offset(x: CGFloat(i) * w)
                    .onTapGesture { glide(to: i) }
                    .transition(.identity)
            }
        }
        // One offset for the whole strip, so every day slides together.
        .offset(x: -CGFloat(pos) * w)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                if dragOrigin == nil, value.translation.height > 40,
                   value.translation.height > abs(value.translation.width) * 1.5 {
                    onPullDown()
                    return
                }
                let origin = dragOrigin ?? pos
                if dragOrigin == nil { span = nil }
                dragOrigin = origin
                // Plain assignment while the finger is down: the strip sits exactly under it.
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) { pos = origin - Double(value.translation.width / Self.itemWidth) }
            }
            .onEnded { value in
                guard dragOrigin != nil else { return }
                dragOrigin = nil
                let velocity = -Double(value.velocity.width / Self.itemWidth)  // days per second
                let predicted = pos + velocity * 0.2
                let target = min(max(Int(predicted.rounded()), liveIndex - 30), liveIndex + 30)
                glide(to: target, velocity: velocity)
            }
    }

    /// Settles on a day, carrying over the finger's speed so a fling never stalls on release.
    private func glide(to target: Int, velocity: Double = 0) {
        let current = Int(pos.rounded())
        let distance = Double(target) - pos
        glideID += 1
        let id = glideID
        // Far jumps (scrubber, month, Today) just land: sliding past dozens of days is what stutters.
        if abs(distance) > 30 {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) {
                span = nil
                pos = Double(target)
            }
            return
        }
        // Keep everything an interrupted glide is still passing through.
        let old = span ?? current...current
        span = min(old.lowerBound, current, target)...max(old.upperBound, current, target)
        let relative = abs(distance) < 0.01 ? 0 : min(max(velocity / distance, -30), 30)
        withAnimation(.interpolatingSpring(mass: 1, stiffness: 200, damping: 28.3, initialVelocity: relative),
                      completionCriteria: .logicallyComplete) {
            pos = Double(target)
        } completion: {
            if glideID == id { span = nil }
        }
    }
}

/// One day in the ribbon: weekday (or the month on the 1st), the date, and dots for open tasks.
private struct DayCell: View {
    let date: Date
    let selected: Bool
    let isToday: Bool
    let colors: [Color]

    private var calendar: Calendar { Loc.calendar }
    private var isFirstOfMonth: Bool { calendar.component(.day, from: date) == 1 }
    private var isWeekend: Bool { calendar.isDateInWeekend(date) }

    var body: some View {
        VStack(spacing: 5) {
            Text(topLabel)
                .font(.caption2.weight(isToday ? .heavy : .semibold))
                .foregroundStyle(isToday ? Theme.textPrimary : selected ? Theme.textSecondary : isFirstOfMonth ? Theme.accent : Theme.textMuted)
                .lineLimit(1)
            Text(date.formatted(.dateTime.day()))
                // Today stands out by weight alone: heavy, in the main text colour (white in dark mode).
                .font(.figure(20, weight: isToday ? .heavy : selected ? .semibold : .regular))
                .foregroundStyle(selected || isToday ? Theme.textPrimary : isWeekend ? Theme.textSecondary : Theme.textPrimary)
            HStack(spacing: 3) {
                ForEach(Array(colors.prefix(3).enumerated()), id: \.offset) { _, color in
                    Circle()
                        .fill(color)
                        .frame(width: 5, height: 5)
                }
            }
            .frame(height: 5)
        }
        .frame(width: 48, height: 72)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Loc.locale)))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var topLabel: String {
        let format: Date.FormatStyle = isFirstOfMonth
            ? .dateTime.month(.abbreviated).locale(Loc.locale)
            : .dateTime.weekday(.abbreviated).locale(Loc.locale)
        return date.formatted(format).replacingOccurrences(of: ".", with: "").uppercased()
    }
}

/// One task row: check, title and notes, then reminder, time stamp and category dot.
struct TaskRow: View {
    let task: TaskItem
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: Theme.space3) {
            Button {
                withAnimation(Theme.quick) { task.isDone.toggle() }
                TaskReminders.sync(task)
            } label: {
                CheckCircle(done: task.isDone, color: task.markColor, size: 22)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .haptic(.success, trigger: task.isDone)
            .accessibilityLabel(task.isDone ? L("Označi kot neopravljeno", "Mark as not done") : L("Označi kot opravljeno", "Mark as done"))

            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .font(.body)
                    .strikethrough(task.isDone, color: Theme.textMuted)
                    .foregroundStyle(task.isDone ? Theme.textMuted : Theme.textPrimary)
                if !task.notes.isEmpty {
                    Text(task.notes)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 0)

            if task.reminderMinutes != nil, !task.isDone {
                Image(systemName: "bell")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.textMuted)
                    .accessibilityLabel(L("Opomnik nastavljen", "Reminder set"))
            }

            if task.hasTime {
                Text(task.date, format: .dateTime.hour().minute())
                    .font(.stamp(14))
                    .foregroundStyle(Theme.textSecondary)
            }

            Circle()
                .fill(task.markColor)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Theme.space4)
        .frame(minHeight: 56)
        .surface(cornerRadius: Theme.rowRadius)
        .contentShape(.rect(cornerRadius: Theme.rowRadius))
        .onTapGesture(perform: onEdit)
        .scaleEffect(task.isDone ? 0.98 : 1)
        .animation(Theme.quick, value: task.isDone)
    }
}

extension Calendar {
    func startOfMonth(for date: Date) -> Date {
        dateInterval(of: .month, for: date)?.start ?? startOfDay(for: date)
    }
}

#Preview {
    CalendarScreen()
        .modelContainer(for: TaskItem.self, inMemory: true)
}
