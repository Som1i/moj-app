import SwiftData
import SwiftUI

/// Reminders: four glass tiles up top (Today, Overdue, Planned, Done) that filter the list,
/// and the list itself grouped the way you think about a day: morning, afternoon, evening, no time.
struct TasksScreen: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TaskItem.date) private var tasks: [TaskItem]
    @State private var filter: Filter = .today
    @State private var editing: TaskItem?
    @State private var newTitle = ""
    @State private var added = 0
    @State private var recentlyDone: Set<PersistentIdentifier> = []
    @FocusState private var addFocused: Bool

    private var calendar: Calendar { Loc.calendar }

    enum Filter: CaseIterable {
        case today, overdue, planned, done

        var title: String {
            switch self {
            case .today: L("Danes", "Today")
            case .overdue: L("Zamujeno", "Overdue")
            case .planned: L("Načrtovano", "Planned")
            case .done: L("Opravljeno", "Done")
            }
        }

        var icon: String {
            switch self {
            case .today: "sun.max.fill"
            case .overdue: "exclamationmark.circle.fill"
            case .planned: "calendar"
            case .done: "checkmark"
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                ArrangeableStack(tab: .tasks, sections: [
                    ArrangeSection("tiles", L("Ploščice", "Tiles")) { header },
                    ArrangeSection("list", L("Seznam", "List")) {
                        VStack(alignment: .leading, spacing: Theme.space6) {
                            if groups.isEmpty {
                                emptyState
                            } else {
                                ForEach(Array(groups.enumerated()), id: \.element.title) { index, group in
                                    groupCard(group).appearEffect(index)
                                }
                            }
                        }
                    },
                ])
                .padding(.horizontal, Theme.space4)
                .padding(.top, Theme.space2)
                .padding(.bottom, Theme.space8)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .background { ScreenBackground() }
            .arrangeable(.tasks)
            .navigationTitle(L("Opomniki", "Reminders"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .safeAreaInset(edge: .bottom) { addField }
            .sheet(item: $editing) { task in TaskEditorView(task: task, defaultDate: task.date) }
            .haptic(trigger: filter)
            .haptic(.impact(weight: .light), trigger: added)
            .animation(Theme.animation, value: filter)
        }
    }

    // MARK: - Header and tiles

    private var header: some View {
        VStack(alignment: .leading, spacing: Theme.space3) {
            Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Loc.locale)).capitalizedFirst)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .padding(.horizontal, Theme.space1)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.space3), GridItem(.flexible())], spacing: Theme.space3) {
                ForEach(Filter.allCases, id: \.self) { tile($0) }
            }
        }
    }

    private func tile(_ value: Filter) -> some View {
        let selected = filter == value
        let shape = RoundedRectangle(cornerRadius: Theme.rowRadius, style: .continuous)
        return Button {
            withAnimation(Theme.quick) { filter = value }
        } label: {
            VStack(alignment: .leading, spacing: Theme.space3) {
                HStack {
                    Image(systemName: value.icon)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(selected ? Theme.accent : Theme.textSecondary)
                    Spacer()
                    Text("\(tasks(for: value).count)")
                        .counting(tasks(for: value).count)
                        .font(.figure(24, weight: .semibold))
                        .foregroundStyle(value == .overdue && !tasks(for: value).isEmpty ? Theme.negative : Theme.textPrimary)
                }
                Text(value.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(selected ? Theme.textPrimary : Theme.textSecondary)
            }
            .padding(Theme.space4)
            .glassEffect(selected ? .regular.tint(Theme.accent.opacity(0.22)).interactive() : .regular.interactive(), in: shape)
            .overlay(shape.strokeBorder(Theme.rim, lineWidth: 1).allowsHitTesting(false))
            .contentShape(shape)
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// One glass card per group: a quiet title with its count above, rows with hairlines inside.
    private func groupCard(_ group: Group) -> some View {
        VStack(alignment: .leading, spacing: Theme.space2) {
            HStack {
                Text(group.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(filter == .overdue ? Theme.negative : Theme.textSecondary)
                Spacer()
                Text("\(group.tasks.count)")
                    .font(.stamp(12))
                    .foregroundStyle(Theme.textMuted)
            }
            .padding(.horizontal, Theme.space4)
            VStack(spacing: 0) {
                ForEach(Array(group.tasks.enumerated()), id: \.element.persistentModelID) { index, task in
                    row(task)
                        .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .trailing).combined(with: .opacity)))
                    if index < group.tasks.count - 1 {
                        Rectangle()
                            .fill(Theme.hairline)
                            .frame(height: 1)
                            .padding(.leading, Theme.space4 + 24 + Theme.space3)
                    }
                }
            }
            .surface(cornerRadius: Theme.rowRadius)
        }
    }

    // MARK: - Rows

    private func row(_ task: TaskItem) -> some View {
        HStack(alignment: .top, spacing: Theme.space3) {
            Button { tick(task) } label: {
                CheckCircle(done: task.isDone, color: task.markColor)
                    .contentShape(.circle.inset(by: -8))
            }
            .buttonStyle(.plain)
            .haptic(.success, trigger: task.isDone)
            .accessibilityLabel(task.isDone ? L("Označi kot neopravljeno", "Mark as not done") : L("Označi kot opravljeno", "Mark as done"))

            Button { editing = task } label: {
                VStack(alignment: .leading, spacing: Theme.space1) {
                    Text(task.title)
                        .font(.body)
                        .foregroundStyle(task.isDone ? Theme.textMuted : Theme.textPrimary)
                        .strikethrough(task.isDone, color: Theme.textMuted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let meta = metaLine(for: task) {
                        meta
                            .font(.footnote)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, Theme.space4)
        .padding(.vertical, Theme.space3)
        .contextMenu {
            Button(task.isDone ? L("Odpri znova", "Reopen") : L("Opravljeno", "Done"),
                   systemImage: task.isDone ? "arrow.uturn.backward" : "checkmark") {
                withAnimation(Theme.animation) { task.isDone.toggle() }
                TaskReminders.sync(task)
            }
            if !task.isDone && !calendar.isDateInToday(task.date) {
                Button(L("Premakni na danes", "Move to today"), systemImage: "sun.max") {
                    withAnimation(Theme.animation) { moveToToday(task) }
                }
            }
            Button(L("Uredi", "Edit"), systemImage: "pencil") { editing = task }
            Button(L("Izbriši", "Delete"), systemImage: "trash", role: .destructive) {
                TaskReminders.cancel(task)
                withAnimation(Theme.animation) { modelContext.delete(task) }
            }
        }
    }

    /// One quiet line under the title: day · time · reminder, notes if there's nothing else.
    private func metaLine(for task: TaskItem) -> Text? {
        let parts = chips(for: task)
        guard !parts.isEmpty else {
            let notes = task.notes == "demo" ? "" : task.notes
            return notes.isEmpty ? nil : Text(notes).foregroundStyle(Theme.textMuted)
        }
        let overdue = parts.first?.warning == true
        let text = parts.map(\.text).joined(separator: " · ")
        return Text(text).foregroundStyle(overdue ? Theme.negative : Theme.textSecondary)
    }

    private struct Chip { let icon: String; let text: String; var warning = false }

    /// When it is and how it reminds you, as small capsules under the title.
    private func chips(for task: TaskItem) -> [Chip] {
        var chips: [Chip] = []
        if filter != .today || !calendar.isDateInToday(task.date) {
            let overdue = !task.isDone && task.date < calendar.startOfDay(for: .now)
            chips.append(Chip(icon: "calendar", text: dayText(task.date), warning: overdue))
        }
        if task.hasTime {
            chips.append(Chip(icon: "clock", text: task.date.formatted(.dateTime.hour().minute())))
        }
        let reminder = ReminderOption(minutes: task.reminderMinutes)
        if reminder != .none && !task.isDone {
            chips.append(Chip(icon: "bell", text: reminder.label(hasTime: task.hasTime)))
        }
        return chips
    }

    private func dayText(_ date: Date) -> String {
        if calendar.isDateInToday(date) { return L("Danes", "Today") }
        if calendar.isDateInTomorrow(date) { return L("Jutri", "Tomorrow") }
        if calendar.isDateInYesterday(date) { return L("Včeraj", "Yesterday") }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Loc.locale))
    }

    private var emptyState: some View {
        VStack(spacing: Theme.space2) {
            Image(systemName: filter == .done ? "tray" : "checkmark.circle")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.textMuted)
            Text(emptyText)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.space8)
    }

    private var emptyText: String {
        switch filter {
        case .today: L("Za danes ni ničesar. Dodaj opomnik spodaj", "Nothing for today. Add a reminder below")
        case .overdue: L("Nič ne zamuja", "Nothing is overdue")
        case .planned: L("Nič ni načrtovano za naprej", "Nothing planned ahead")
        case .done: L("Še nič opravljenega", "Nothing done yet")
        }
    }

    private var addField: some View {
        HStack(spacing: Theme.space2) {
            Image(systemName: "plus")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 40, height: 40)
                .overlay(Circle().strokeBorder(Theme.rim, lineWidth: 1))
            TextField(L("Nov opomnik za danes", "New reminder for today"), text: $newTitle)
                .focused($addFocused)
                .submitLabel(.done)
                .onSubmit(add)
        }
        .padding(.horizontal, Theme.space2)
        .frame(height: 56)
        .glassEffect(.regular, in: .capsule)
        .overlay(Capsule().strokeBorder(Theme.rim, lineWidth: 1).allowsHitTesting(false))
        .padding(.horizontal, Theme.space4)
        .padding(.bottom, Theme.space2)
    }

    // MARK: - Data

    private struct Group {
        let title: String
        let tasks: [TaskItem]
    }

    private func tasks(for value: Filter) -> [TaskItem] {
        let today = calendar.startOfDay(for: .now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        switch value {
        case .today: return tasks.filter { $0.date >= today && $0.date < tomorrow && (!$0.isDone || lingering($0)) }
        case .overdue: return tasks.filter { (!$0.isDone || lingering($0)) && $0.date < today }
        case .planned: return tasks.filter { (!$0.isDone || lingering($0)) && $0.date >= tomorrow }
        case .done: return tasks.filter(\.isDone).sorted { $0.date > $1.date }
        }
    }

    private var groups: [Group] {
        let list = tasks(for: filter)
        let result: [Group]
        switch filter {
        case .today:
            // Today by part of the day, as you'd plan it.
            func part(_ range: Range<Int>) -> [TaskItem] {
                list.filter { $0.hasTime && range.contains(calendar.component(.hour, from: $0.date)) }
            }
            result = [
                Group(title: L("Brez ure", "Anytime"), tasks: list.filter { !$0.hasTime }),
                Group(title: L("Zjutraj", "Morning"), tasks: part(0..<12)),
                Group(title: L("Popoldne", "Afternoon"), tasks: part(12..<18)),
                Group(title: L("Zvečer", "Evening"), tasks: part(18..<24)),
            ]
        case .overdue, .planned:
            // One group per day, in date order.
            let byDay = Dictionary(grouping: list) { calendar.startOfDay(for: $0.date) }
            result = byDay.keys.sorted().map { Group(title: dayText($0), tasks: byDay[$0] ?? []) }
        case .done:
            result = [Group(title: L("Nazadnje opravljeno", "Recently done"), tasks: Array(list.prefix(40)))]
        }
        return result.filter { !$0.tasks.isEmpty }
    }

    private func lingering(_ task: TaskItem) -> Bool { recentlyDone.contains(task.persistentModelID) }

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
            filter = .today
        }
        newTitle = ""
        added += 1
        addFocused = true
    }

    private func moveToToday(_ task: TaskItem) {
        let time = calendar.dateComponents([.hour, .minute], from: task.date)
        task.date = calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: .now) ?? .now
        TaskReminders.sync(task)
    }
}
