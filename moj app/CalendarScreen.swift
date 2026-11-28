import SwiftData
import SwiftUI

/// The calendar tab: the selected day's progress, the month grid and the day's tasks.
struct CalendarScreen: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TaskItem.date) private var allTasks: [TaskItem]

    @State private var displayedMonth = Calendar.current.startOfMonth(for: .now)
    @State private var selectedDate = Calendar.current.startOfDay(for: .now)
    @State private var editor: EditorRoute?
    @State private var showingSettings = false

    private var calendar: Calendar { Loc.calendar }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.space4) {
                    header
                        .padding(.bottom, Theme.space2)
                    VStack(alignment: .leading, spacing: Theme.space4) {
                        daySummaryCard
                        calendarCard
                    }
                    .appearEffect(0)
                    tasksSection
                        .padding(.top, Theme.space4)
                        .appearEffect(1)
                }
                .padding(.horizontal, Theme.space4)
                .padding(.top, Theme.space2)
                .padding(.bottom, Theme.space8)
            }
            .scrollIndicators(.hidden)
            .background { ScreenBackground() }
            .navigationTitle(L("Koledar", "Calendar"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { toolbar }
            .sheet(isPresented: $showingSettings) { SettingsView() }
            .sheet(item: $editor) { route in
                switch route {
                case .new(let day): TaskEditorView(defaultDate: day)
                case .edit(let task): TaskEditorView(task: task, defaultDate: task.date)
                }
            }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarLeading) {
            Button(L("Nastavitve", "Settings"), systemImage: "gearshape") { showingSettings = true }
                .tint(Theme.textPrimary)
            Button(L("Danes", "Today"), systemImage: "calendar.badge.clock") { jump(to: .now) }
                .tint(Theme.textPrimary)
                .disabled(isShowingToday)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { editor = .new(selectedDate) } label: {
                Image(systemName: "plus").foregroundStyle(Theme.onAccent)
            }
            .accessibilityLabel(L("Novo opravilo", "New task"))
                .buttonStyle(.glassProminent)
                .tint(Theme.accent)
                .foregroundStyle(Theme.onAccent)
        }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: Theme.space1) {
                Text(displayedMonth.formatted(.dateTime.year().locale(Loc.locale)))
                    .font(.stamp(13))
                    .foregroundStyle(Theme.textSecondary)
                Text(displayedMonth.formatted(.dateTime.month(.wide).locale(Loc.locale)).capitalizedFirst)
                    .font(.figure(32))
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText())
            }
            Spacer()
            GlassEffectContainer(spacing: Theme.space2) {
                HStack(spacing: Theme.space2) {
                    monthButton(L("Prejšnji mesec", "Previous month"), icon: "chevron.left", by: -1)
                    monthButton(L("Naslednji mesec", "Next month"), icon: "chevron.right", by: 1)
                }
            }
        }
        .haptic(trigger: displayedMonth)
    }

    private func monthButton(_ title: String, icon: String, by value: Int) -> some View {
        Button { changeMonth(by: value) } label: {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel(title)
    }

    private var daySummaryCard: some View {
        let tasks = tasksForSelectedDay
        let done = tasks.filter(\.isDone).count
        let progress = tasks.isEmpty ? 0 : Double(done) / Double(tasks.count)

        return VStack(alignment: .leading, spacing: Theme.space3) {
            HStack(alignment: .firstTextBaseline) {
                MetaLabel(calendar.isDateInToday(selectedDate) ? L("Danes", "Today") : L("Izbrani dan", "Selected day"))
                Spacer()
                Text(tasks.isEmpty ? L("ni opravil", "no tasks") : L("\(done) od \(tasks.count) opravljenih", "\(done) of \(tasks.count) done"))
                    .font(.stamp(13))
                    .foregroundStyle(Theme.textSecondary)
                    .contentTransition(.numericText())
            }

            HStack(alignment: .firstTextBaseline, spacing: Theme.space2) {
                Text(selectedDate.formatted(.dateTime.weekday(.wide).locale(Loc.locale)).capitalizedFirst)
                    .font(.figure(28))
                    .foregroundStyle(Theme.textPrimary)
                Text(selectedDate.formatted(.dateTime.day().month(.wide).locale(Loc.locale)))
                    .font(.body)
                    .foregroundStyle(Theme.textSecondary)
            }
            .contentTransition(.opacity)

            ProgressBar(progress: progress)
                .padding(.top, Theme.space1)
        }
        .card()
        .animation(Theme.animation, value: selectedDate)
        .haptic(.success, trigger: done)
    }

    private var calendarCard: some View {
        MonthCalendarView(
            month: displayedMonth,
            selectedDate: $selectedDate,
            taskColors: taskColorsByDay
        )
        .card(padding: Theme.space3)
        // Simultaneous, so a vertical drag on the grid still scrolls the page.
        .simultaneousGesture(monthSwipe)
    }

    private var tasksSection: some View {
        VStack(alignment: .leading, spacing: Theme.space2) {
            HStack(alignment: .firstTextBaseline) {
                Text(L("Opravila", "Tasks"))
                    .font(.headline.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                if !tasksForSelectedDay.isEmpty {
                    Text("\(tasksForSelectedDay.count)")
                        .font(.stamp(13))
                        .foregroundStyle(Theme.textMuted)
                }
            }
            .padding(.horizontal, Theme.space1)
            .padding(.bottom, Theme.space1)

            if tasksForSelectedDay.isEmpty {
                emptyDay
            } else {
                ForEach(tasksForSelectedDay) { task in
                    TaskRow(task: task) { editor = .edit(task) }
                        .contextMenu {
                            Button(L("Uredi", "Edit"), systemImage: "pencil") { editor = .edit(task) }
                            Button(task.isDone ? L("Označi kot neopravljeno", "Mark as not done") : L("Označi kot opravljeno", "Mark as done"),
                                   systemImage: task.isDone ? "arrow.uturn.backward" : "checkmark") {
                                withAnimation(Theme.animation) { task.isDone.toggle() }
                                TaskReminders.sync(task)
                            }
                            Button(L("Izbriši", "Delete"), systemImage: "trash", role: .destructive) {
                                TaskReminders.cancel(task)
                                withAnimation(Theme.animation) { modelContext.delete(task) }
                            }
                        }
                        .transition(.opacity)
                }
            }
        }
        .animation(Theme.animation, value: tasksForSelectedDay.map(\.persistentModelID))
    }

    private var emptyDay: some View {
        VStack(alignment: .leading, spacing: Theme.space1) {
            Text(L("Nič načrtovanega", "Nothing planned"))
                .font(.body.weight(.medium))
                .foregroundStyle(Theme.textPrimary)
            Text(L("Dodaj opravilo s tipko + zgoraj desno", "Add a task with + in the top right"))
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
        .card()
    }

    private var monthSwipe: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                let dx = value.translation.width
                guard abs(dx) > abs(value.translation.height), abs(dx) > 50 else { return }
                changeMonth(by: dx < 0 ? 1 : -1)
            }
    }

    // MARK: - Data

    private var isShowingToday: Bool {
        calendar.isDateInToday(selectedDate)
            && calendar.isDate(displayedMonth, equalTo: .now, toGranularity: .month)
    }

    private var tasksForSelectedDay: [TaskItem] {
        allTasks
            .filter { calendar.isDate($0.date, inSameDayAs: selectedDate) }
            .sorted { lhs, rhs in
                if lhs.isDone != rhs.isDone { return !lhs.isDone }
                if lhs.hasTime != rhs.hasTime { return lhs.hasTime }
                if lhs.hasTime { return lhs.date < rhs.date }
                return lhs.createdAt < rhs.createdAt
            }
    }

    private var taskColorsByDay: [Date: [Color]] {
        Dictionary(grouping: allTasks.filter { !$0.isDone }) { calendar.startOfDay(for: $0.date) }
            .mapValues { $0.map(\.color) }
    }

    // MARK: - Navigation

    private func changeMonth(by value: Int) {
        guard let month = calendar.date(byAdding: .month, value: value, to: displayedMonth) else { return }
        withAnimation(Theme.animation) {
            displayedMonth = month
            selectedDate = calendar.isDate(month, equalTo: .now, toGranularity: .month)
                ? calendar.startOfDay(for: .now)
                : month
        }
    }

    private func jump(to date: Date) {
        withAnimation(Theme.animation) {
            displayedMonth = calendar.startOfMonth(for: date)
            selectedDate = calendar.startOfDay(for: date)
        }
    }
}

// MARK: - Supporting views

private enum EditorRoute: Identifiable {
    case new(Date)
    case edit(TaskItem)

    var id: String {
        switch self {
        case .new(let date): "new-\(date.timeIntervalSince1970)"
        case .edit(let task): "edit-\(task.persistentModelID.hashValue)"
        }
    }
}

/// One task row: check, title and notes, then reminder, time stamp and category dot.
private struct TaskRow: View {
    let task: TaskItem
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: Theme.space3) {
            Button {
                withAnimation(Theme.quick) { task.isDone.toggle() }
                TaskReminders.sync(task)
            } label: {
                Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(task.isDone ? Theme.accent : Theme.textMuted)
                    .contentTransition(.symbolEffect(.replace))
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
                .fill(task.color)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Theme.space4)
        .frame(minHeight: 56)
        .surface(cornerRadius: Theme.rowRadius)
        .contentShape(.rect(cornerRadius: Theme.rowRadius))
        .onTapGesture(perform: onEdit)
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
