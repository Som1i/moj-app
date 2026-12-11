import SwiftData
import SwiftUI

// Widgets you can drop on any tab from the edit panel's library. Each one is self-contained:
// it reads its own data, so it works wherever it's placed.

enum AppWidget: String, CaseIterable, Identifiable {
    case tasksToday, overdue, nextUp, earnings, workTimer, focus, habits, gymWeek, freshness, mind, activity

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tasksToday: L("Taski za danes", "Tasks for today")
        case .overdue: L("Zamujeno", "Overdue")
        case .nextUp: L("Naslednje", "Next up")
        case .earnings: L("Zaslužek ta teden", "Earned this week")
        case .workTimer: L("Merilec dela", "Work timer")
        case .focus: L("Fokus", "Focus")
        case .habits: L("Navade", "Habits")
        case .gymWeek: L("Fitnes ta teden", "Gym this week")
        case .freshness: L("Svežina mišic", "Muscle freshness")
        case .mind: L("Shranjeno", "Saved")
        case .activity: L("Aktivnost", "Activity")
        }
    }

    var icon: String {
        switch self {
        case .tasksToday: "checklist"
        case .overdue: "exclamationmark.circle"
        case .nextUp: "clock"
        case .earnings: "eurosign"
        case .workTimer: "stopwatch"
        case .focus: "timer"
        case .habits: "hourglass"
        case .gymWeek: "dumbbell"
        case .freshness: "figure.strengthtraining.traditional"
        case .mind: "brain"
        case .activity: "square.grid.3x3"
        }
    }

    @ViewBuilder var view: some View {
        switch self {
        case .tasksToday: TasksTodayWidget()
        case .overdue: OverdueWidget()
        case .nextUp: NextUpWidget()
        case .earnings: EarningsWidget()
        case .workTimer: WorkTimerWidget()
        case .focus: FocusWidgetCard()
        case .habits: HabitsWidget()
        case .gymWeek: GymWeekWidget()
        case .freshness: FreshnessWidget()
        case .mind: MindWidget()
        case .activity: ActivityWidget()
        }
    }
}

/// The frame every widget shares: icon and title, then the content, on a glass card.
private struct WidgetCard<Content: View>: View {
    let widget: AppWidget
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.space3) {
            Label(widget.title, systemImage: widget.icon)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
            content
        }
        .padding(Theme.space4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface()
    }
}

private func quiet(_ text: String) -> some View {
    Text(text).font(.footnote).foregroundStyle(Theme.textMuted)
}

// MARK: - Tasks

private struct TasksTodayWidget: View {
    @Query(sort: \TaskItem.date) private var tasks: [TaskItem]

    var body: some View {
        let today = tasks.filter { Loc.calendar.isDateInToday($0.date) }
        let open = today.filter { !$0.isDone }
        WidgetCard(widget: .tasksToday) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.space2) {
                Text("\(today.count - open.count)/\(today.count)")
                    .font(.figure(26, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .counting(open.count)
                quiet(L("opravljenih", "done"))
            }
            ProgressBar(progress: today.isEmpty ? 0 : Double(today.count - open.count) / Double(today.count))
            ForEach(open.prefix(5)) { task in
                HStack(spacing: Theme.space3) {
                    Button {
                        withAnimation(Theme.quick) { task.isDone.toggle() }
                        TaskReminders.sync(task)
                    } label: {
                        CheckCircle(done: task.isDone, color: task.markColor, size: 22)
                    }
                    .buttonStyle(.plain)
                    Text(task.title)
                        .font(.body)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    if task.hasTime {
                        Text(task.date, format: .dateTime.hour().minute())
                            .font(.stamp(12))
                            .foregroundStyle(Theme.textMuted)
                    }
                }
            }
            if open.isEmpty { quiet(L("Vse za danes je opravljeno", "Everything for today is done")) }
        }
    }
}

private struct OverdueWidget: View {
    @Query(sort: \TaskItem.date) private var tasks: [TaskItem]

    var body: some View {
        let calendar = Loc.calendar
        let overdue = tasks.filter { !$0.isDone && $0.date < calendar.startOfDay(for: .now) }
        WidgetCard(widget: .overdue) {
            if overdue.isEmpty {
                quiet(L("Nič ne zamuja", "Nothing is overdue"))
            } else {
                Text("\(overdue.count)")
                    .font(.figure(26, weight: .semibold))
                    .foregroundStyle(Theme.negative)
                ForEach(overdue.prefix(3)) { task in
                    Text(task.title).font(.subheadline).foregroundStyle(Theme.textPrimary).lineLimit(1)
                }
                Button(L("Vse premakni na danes", "Move all to today")) {
                    withAnimation(Theme.animation) {
                        for task in overdue {
                            let time = calendar.dateComponents([.hour, .minute], from: task.date)
                            task.date = calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: .now) ?? .now
                            TaskReminders.sync(task)
                        }
                    }
                }
                .appButton(.secondary)
            }
        }
    }
}

private struct NextUpWidget: View {
    @Query(sort: \TaskItem.date) private var tasks: [TaskItem]

    var body: some View {
        let next = tasks.first { $0.hasTime && !$0.isDone && $0.date.addingTimeInterval(Double($0.durationMinutes) * 60) > .now }
        WidgetCard(widget: .nextUp) {
            if let next {
                HStack(alignment: .firstTextBaseline) {
                    Text(next.date, format: .dateTime.hour().minute())
                        .font(.figure(30, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(next.date.formatted(.relative(presentation: .named).locale(Loc.locale)))
                        .font(.footnote)
                        .foregroundStyle(Theme.accent)
                }
                Text(next.title).font(.body.weight(.medium)).foregroundStyle(Theme.textPrimary).lineLimit(2)
            } else {
                quiet(L("Nič več z uro", "Nothing else with a time"))
            }
        }
    }
}

// MARK: - Earnings

private struct EarningsWidget: View {
    @Query private var sessions: [WorkSession]
    @AppStorage(WorkTimer.currencyKey) private var currency: String = WorkTimer.defaultCurrency

    var body: some View {
        let calendar = Loc.calendar
        let week = calendar.dateInterval(of: .weekOfYear, for: .now) ?? DateInterval(start: .now, duration: 0)
        let lastStart = calendar.date(byAdding: .day, value: -7, to: week.start) ?? week.start
        let now = sessions.filter { week.contains($0.start) }
        let total = now.reduce(0) { $0 + $1.earnings }
        let last = sessions.filter { $0.start >= lastStart && $0.start < week.start }.reduce(0) { $0 + $1.earnings }
        WidgetCard(widget: .earnings) {
            Text(Money.format(total, code: currency))
                .font(.figure(28, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .counting(total)
            HStack {
                Text(L("\(Int(now.reduce(0) { $0 + $1.hours })) ur", "\(Int(now.reduce(0) { $0 + $1.hours })) h"))
                    .font(.stamp(12))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                if last > 0 { ChangeText(change: total / last - 1, comparedTo: L("od prejšnjega", "vs last week")) }
            }
        }
    }
}

private struct WorkTimerWidget: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(WorkTimer.startKey) private var start: Double = 0
    @AppStorage(WorkTimer.rateKey) private var rate: Double = WorkTimer.defaultRate
    @AppStorage(WorkTimer.currencyKey) private var currency: String = WorkTimer.defaultCurrency

    var body: some View {
        WidgetCard(widget: .workTimer) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let elapsed = start > 0 ? context.date.timeIntervalSince1970 - start : 0
                HStack(alignment: .firstTextBaseline) {
                    Text(Duration.clock(elapsed))
                        .font(.figure(28, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(Money.format(elapsed / 3600 * rate, code: currency))
                        .font(.stamp(14))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Button(start > 0 ? L("Ustavi", "Stop") : L("Začni delo", "Start work"),
                   systemImage: start > 0 ? "stop.fill" : "play.fill") {
                withAnimation(Theme.animation) {
                    if start > 0 {
                        WorkTimer.stop(startedAt: start, rate: rate, in: modelContext)
                        start = 0
                    } else {
                        start = Date.now.timeIntervalSince1970
                    }
                }
            }
            .appButton(start > 0 ? .secondary : .primary)
        }
    }
}

// MARK: - Focus and habits

private struct FocusWidgetCard: View {
    private var focus: FocusTimer { FocusTimer.shared }

    var body: some View {
        WidgetCard(widget: .focus) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                HStack(alignment: .firstTextBaseline) {
                    Text(FocusScreen.clock(focus.remaining(at: context.date)))
                        .font(.figure(28, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(L("\(focus.todayCount) danes", "\(focus.todayCount) today"))
                        .font(.stamp(12))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Button(focus.isRunning ? L("Pavza", "Pause") : L("Začni fokus", "Start focus"),
                   systemImage: focus.isRunning ? "pause.fill" : "play.fill") {
                withAnimation(Theme.animation) { focus.isRunning ? focus.pause() : focus.start() }
            }
            .appButton(focus.isRunning ? .secondary : .primary)
        }
    }
}

private struct HabitsWidget: View {
    @Query private var habits: [Habit]

    var body: some View {
        WidgetCard(widget: .habits) {
            if habits.isEmpty {
                quiet(L("Dodaj navado, ki jo želiš opustiti", "Add a habit you want to quit"))
            } else {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    VStack(spacing: Theme.space2) {
                        ForEach(habits.sorted { $0.days() > $1.days() }) { habit in
                            let p = StreakFormat.parts(habit.elapsed(at: context.date))
                            HStack {
                                Circle().fill(habit.color).frame(width: 8, height: 8)
                                Text(habit.name).font(.subheadline).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                Spacer()
                                Text("\(p.days) d \(p.hours) h \(p.minutes) min")
                                    .font(.stamp(13, weight: .medium))
                                    .foregroundStyle(Theme.textPrimary)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Training

private struct GymWeekWidget: View {
    @Query private var workouts: [Workout]

    var body: some View {
        let calendar = Loc.calendar
        let start = calendar.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let week = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        let trained = Set(workouts.filter { $0.finishedAt != nil }.map { calendar.startOfDay(for: $0.date) })
        WidgetCard(widget: .gymWeek) {
            HStack(spacing: 0) {
                ForEach(week, id: \.self) { day in
                    VStack(spacing: Theme.space2) {
                        Text(day.formatted(.dateTime.weekday(.narrow).locale(Loc.locale)))
                            .font(.caption)
                            .foregroundStyle(calendar.isDateInToday(day) ? Theme.textPrimary : Theme.textMuted)
                        Circle()
                            .fill(trained.contains(day) ? Theme.accent : Theme.textPrimary.opacity(0.08))
                            .frame(width: 30, height: 30)
                            .overlay {
                                if trained.contains(day) {
                                    Image(systemName: "dumbbell.fill").font(.system(size: 11)).foregroundStyle(Theme.onAccent)
                                }
                            }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

private struct FreshnessWidget: View {
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]

    var body: some View {
        let fresh = MuscleFreshness.freshness(Array(workouts.prefix(30)))
        WidgetCard(widget: .freshness) {
            ForEach(MuscleGroup.allCases) { group in
                HStack(spacing: Theme.space3) {
                    Text(group.title).font(.footnote).foregroundStyle(Theme.textSecondary).frame(width: 80, alignment: .leading)
                    ProgressBar(progress: fresh[group] ?? 1)
                    Text("\(Int((fresh[group] ?? 1) * 100))%")
                        .font(.stamp(11))
                        .foregroundStyle(Theme.textMuted)
                        .frame(width: 36, alignment: .trailing)
                }
            }
        }
    }
}

// MARK: - Mind and activity

private struct MindWidget: View {
    @Query(sort: \MindItem.createdAt, order: .reverse) private var items: [MindItem]
    @State private var open: MindItem?

    var body: some View {
        WidgetCard(widget: .mind) {
            if items.isEmpty {
                quiet(L("Shrani povezavo, zapisek ali posnetek", "Save a link, a note or a screenshot"))
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: Theme.space2) {
                        ForEach(items) { item in
                            Button { open = item } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    if item.imageData != nil {
                                        MindImage(data: item.imageData)
                                            .frame(width: 110, height: 64)
                                            .clipShape(.rect(cornerRadius: 10, style: .continuous))
                                    }
                                    Text(item.title.isEmpty ? item.host : item.title)
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle(Theme.textPrimary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .frame(width: 110, alignment: .topLeading)
                                .padding(Theme.space2)
                                .background(Theme.textPrimary.opacity(0.06), in: .rect(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .sheet(item: $open) { MindItemView(item: $0) }
    }
}

private struct ActivityWidget: View {
    @Query private var tasks: [TaskItem]

    var body: some View {
        let calendar = Loc.calendar
        let weeks = 12
        let start = calendar.date(byAdding: .day, value: -(weeks * 7 - 1), to: calendar.startOfDay(for: .now)) ?? .now
        let counts = Dictionary(grouping: tasks.filter { $0.isDone && $0.date >= start }) { calendar.startOfDay(for: $0.date) }
            .mapValues(\.count)
        let peak = max(counts.values.max() ?? 1, 1)
        WidgetCard(widget: .activity) {
            HStack(spacing: 4) {
                ForEach(0..<weeks, id: \.self) { week in
                    VStack(spacing: 4) {
                        ForEach(0..<7, id: \.self) { weekday in
                            let day = calendar.date(byAdding: .day, value: week * 7 + weekday, to: start) ?? start
                            let count = counts[day] ?? 0
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(day > .now ? Color.clear
                                      : count == 0 ? Theme.textPrimary.opacity(0.07)
                                      : Theme.accent.opacity(0.25 + 0.75 * Double(count) / Double(peak)))
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
        }
    }
}
