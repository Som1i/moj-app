import SwiftData
import SwiftUI

/// A day's timetable: 24 hour rows, timed tasks as blocks you hold and drag to a new time
/// (snapping to 15 minutes with a tick each step), and a grip to stretch how long they take.
/// Untimed tasks can be dropped onto it to give them a time.
struct DayTimeline: View {
    let day: Date
    let tasks: [TaskItem]
    @Binding var isDragging: Bool
    /// A time tapped on the timetable that's waiting for a title, drawn as a ghost block.
    var pending: Date?
    let onEdit: (TaskItem) -> Void
    /// Tapping an empty hour: the time under the finger, on the half hour.
    let onTapTime: (Date) -> Void
    /// A task's `dragID` and the time it was dropped at.
    let onDrop: (String, Date) -> Bool

    static let hourHeight: CGFloat = 48
    static let labelWidth: CGFloat = 40
    static let step = 15

    @State private var moving: PersistentIdentifier?
    /// The finger's travel in points, followed exactly so the block never lags or jumps.
    @State private var moveY: CGFloat = 0
    @State private var resizing: PersistentIdentifier?
    @State private var resizeY: CGFloat = 0
    /// Last snapped values, so each 15-minute step ticks once.
    @State private var lastSnap = 0
    @State private var ticks = 0
    @State private var pickups = 0
    @State private var drops = 0

    private static let space = "timeline"
    /// One short ease-out for every landing: no bounce, nothing to keep computing after it stops.
    private static let settle = Animation.snappy(duration: 0.26)

    private var calendar: Calendar { Loc.calendar }

    var body: some View {
        ZStack(alignment: .topLeading) {
            hourGrid
                .contentShape(.rect)
                .onTapGesture { location in
                    let half = min(max(Int(location.y / Self.hourHeight * 2), 0), 47) * 30
                    onTapTime(date(atMinutes: half))
                }
            if let pending {
                ghost(at: pending)
            }
            GeometryReader { geo in
                let width = geo.size.width - Self.labelWidth - 4
                ForEach(layout(), id: \.task.persistentModelID) { slot in
                    block(slot, width: width)
                }
            }
            if calendar.isDateInToday(day) {
                nowLine
            }
        }
        .frame(height: Self.hourHeight * 24)
        .coordinateSpace(.named(Self.space))
        .dropDestination(for: String.self) { items, location in
            guard let id = items.first else { return false }
            return onDrop(id, date(atMinutes: minutes(at: location.y)))
        }
        .haptic(trigger: ticks)
        .haptic(.impact(weight: .medium), trigger: pickups)
        .haptic(.impact(flexibility: .soft, intensity: 0.8), trigger: drops)
    }

    // MARK: Grid

    private var hourGrid: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                HStack(alignment: .top, spacing: 4) {
                    Text(String(format: "%02d", hour))
                        .font(.stamp(12))
                        .foregroundStyle(Theme.textMuted)
                        .frame(width: Self.labelWidth, alignment: .leading)
                        .offset(y: -6)
                    Rectangle()
                        .fill(Theme.textMuted.opacity(0.18))
                        .frame(height: 0.5)
                }
                .frame(height: Self.hourHeight, alignment: .top)
                .id(HourID(day: calendar.startOfDay(for: day), hour: hour))
            }
        }
    }

    private func ghost(at time: Date) -> some View {
        let c = calendar.dateComponents([.hour, .minute], from: time)
        let minutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .background(Theme.accent.opacity(0.10), in: .rect(cornerRadius: 8, style: .continuous))
            .overlay(alignment: .topLeading) {
                Text("\(clock(minutes)) · \(L("novo opravilo", "new task"))")
                    .font(.stamp(13))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, Theme.space2)
                    .padding(.top, 4)
            }
            .frame(height: y(for: 60) - 2)
            .padding(.leading, Self.labelWidth + 4)
            .offset(y: y(for: minutes))
            .transition(.opacity.combined(with: .scale(scale: 0.95)))
            .allowsHitTesting(false)
    }

    private var nowLine: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let minutes = calendar.dateComponents([.hour, .minute], from: context.date)
            let y = y(for: (minutes.hour ?? 0) * 60 + (minutes.minute ?? 0))
            HStack(spacing: 0) {
                Circle().fill(.red).frame(width: 8, height: 8)
                Rectangle().fill(.red).frame(height: 1.5)
            }
            .padding(.leading, Self.labelWidth)
            .offset(y: y - 4)
            .allowsHitTesting(false)
        }
    }

    // MARK: Blocks

    private struct Slot {
        let task: TaskItem
        let column: Int
        let columns: Int
    }

    /// Side by side where blocks overlap, full width otherwise.
    private func layout() -> [Slot] {
        let sorted = tasks.sorted { start($0) < start($1) }
        var slots: [Slot] = []
        var cluster: [(TaskItem, Int)] = []
        var columnEnds: [Int] = []
        var clusterEnd = -1

        func flush() {
            let count = max(columnEnds.count, 1)
            slots += cluster.map { Slot(task: $0.0, column: $0.1, columns: count) }
            cluster = []
            columnEnds = []
        }

        for task in sorted {
            let s = start(task), e = s + duration(task)
            if s >= clusterEnd { flush() }
            if let free = columnEnds.firstIndex(where: { $0 <= s }) {
                columnEnds[free] = e
                cluster.append((task, free))
            } else {
                columnEnds.append(e)
                cluster.append((task, columnEnds.count - 1))
            }
            clusterEnd = max(clusterEnd, e)
        }
        flush()
        return slots
    }

    private func block(_ slot: Slot, width: CGFloat) -> some View {
        let task = slot.task
        let id = task.persistentModelID
        let isMoving = moving == id
        let isResizing = resizing == id
        let active = isMoving || isResizing
        let startMin = start(task)
        let length = duration(task)
        // Live geometry follows the finger; the snapped values drive the label and the landing outline.
        let liveY = y(for: startMin) + (isMoving ? clampedMoveY(task) : 0)
        let liveHeight = y(for: length) + (isResizing ? clampedResizeY(task) : 0)
        let snappedStart = startMin + (isMoving ? snapMove(task) : 0)
        let snappedLength = length + (isResizing ? snapResize(task) : 0)
        let columnWidth = width / CGFloat(slot.columns)
        let x = Self.labelWidth + 4 + columnWidth * CGFloat(slot.column)

        return ZStack(alignment: .topLeading) {
            if active {
                // Where the block will land when you let go.
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(task.markColor.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    .frame(width: max(columnWidth - 3, 20), height: max(y(for: snappedLength) - 2, 18))
                    .offset(x: x, y: y(for: snappedStart))
                    .animation(.snappy(duration: 0.14), value: snappedStart)
                    .animation(.snappy(duration: 0.14), value: snappedLength)
                    .transition(.opacity)
            }

            let blockHeight = max(liveHeight - 2, 18)
            // Under ~50 min there is room for one line only: title and start time side by side.
            let compact = blockHeight < 44
            let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
            let range = "\(clock(snappedStart))–\(clock(snappedStart + snappedLength))"

            Group {
                if compact {
                    HStack(spacing: Theme.space1) {
                        reminderIcon(task)
                        title(task, size: 14)
                        // The time sits right next to the title; while moving or stretching it shows the
                        // whole range and wins the space, so the title truncates instead.
                        Text(active ? range : clock(snappedStart))
                            .font(.stamp(12))
                            .foregroundStyle(active ? Theme.textPrimary : Theme.textSecondary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                            .layoutPriority(1)
                        Spacer(minLength: 0)
                        if blockHeight >= 20 { checkButton(task, size: 16) }
                    }
                    .padding(.leading, Theme.space2 + 3)
                    .padding(.trailing, Theme.space1 + 2)
                    .frame(width: max(columnWidth - 3, 20), height: blockHeight,
                           alignment: blockHeight < 32 ? .leading : .topLeading)
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .top, spacing: Theme.space1) {
                            reminderIcon(task)
                            title(task, size: 15)
                                .lineLimit(blockHeight >= y(for: 75) ? 2 : 1)
                            Spacer(minLength: 0)
                            checkButton(task, size: 18)
                        }
                        Text(range)
                            .font(.stamp(13))
                            .foregroundStyle(Theme.textSecondary)
                            .monospacedDigit()
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, Theme.space2 + 3)
                    .padding(.trailing, Theme.space2)
                    .padding(.vertical, Theme.space1)
                    .frame(width: max(columnWidth - 3, 20), height: blockHeight, alignment: .topLeading)
                }
            }
            // Nothing ever spills out of the block, however short it gets.
            .clipShape(shape)
            .background {
                // Liquid Glass tinted with the task's colour; the stripe on the left keeps the colour readable.
                shape
                    .fill(.clear)
                    .glassEffect(.regular.tint(task.color.opacity(task.isDone ? 0.10 : active ? 0.40 : 0.28)), in: shape)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(task.isClear ? .clear : task.color.opacity(task.isDone ? 0.5 : 1))
                            .frame(width: 3)
                    }
                    .clipShape(shape)
            }
            .overlay(alignment: .bottom) {
                // Grip to stretch or shorten the block: quiet, inside the block, with a tall invisible
                // strip below so it's easy to catch.
                Capsule()
                    .fill(Theme.textPrimary.opacity(isResizing ? 0.7 : 0.25))
                    .frame(width: isResizing ? 28 : 18, height: 3)
                    .opacity(blockHeight >= 28 || isResizing ? 1 : 0)
                    .padding(.bottom, 3)
                    .frame(maxWidth: .infinity, minHeight: 22, alignment: .bottom)
                    .contentShape(.rect)
                    .offset(y: 8)
                    .highPriorityGesture(resizeGesture(task))
                    .animation(Theme.quick, value: isResizing)
            }
            .overlay {
                if active {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Theme.textPrimary.opacity(0.35), lineWidth: 1)
                }
            }
            .scaleEffect(isMoving ? 1.02 : 1, anchor: .top)
            .offset(x: x, y: liveY)
            .onTapGesture { onEdit(task) }
            .gesture(moveGesture(task))
        }
        .zIndex(active ? 1 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityHint(L("Pridrži in povleci za drug čas", "Hold and drag to change the time"))
    }

    @ViewBuilder
    private func reminderIcon(_ task: TaskItem) -> some View {
        if task.reminderMinutes != nil && !task.isDone {
            Image(systemName: "bell.fill")
                .font(.system(size: 11))
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func title(_ task: TaskItem, size: CGFloat) -> some View {
        Text(task.title)
            .font(.system(size: size, weight: .semibold))
            .strikethrough(task.isDone, color: Theme.textMuted)
            .foregroundStyle(task.isDone ? Theme.textMuted : Theme.textPrimary)
            .lineLimit(1)
    }

    private func checkButton(_ task: TaskItem, size: CGFloat) -> some View {
        Button {
            withAnimation(Theme.quick) { task.isDone.toggle() }
            TaskReminders.sync(task)
        } label: {
            Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                .font(.system(size: size))
                .foregroundStyle(task.isDone ? Theme.accent : Theme.textMuted)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .haptic(.success, trigger: task.isDone)
    }

    private func moveGesture(_ task: TaskItem) -> some Gesture {
        LongPressGesture(minimumDuration: 0.22)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space)))
            .onChanged { value in
                guard case .second(true, let drag) = value else { return }
                if moving != task.persistentModelID {
                    withAnimation(.snappy(duration: 0.2)) {
                        moving = task.persistentModelID
                    }
                    moveY = 0
                    lastSnap = 0
                    isDragging = true
                    pickups += 1
                }
                moveY = drag?.translation.height ?? 0
                let snapped = snapMove(task)
                if snapped != lastSnap {
                    lastSnap = snapped
                    ticks += 1
                }
            }
            .onEnded { value in
                guard moving == task.persistentModelID else { return }
                let change = snapMove(task)
                // Glide from where the finger left it into the snapped slot.
                withAnimation(Self.settle) {
                    if change != 0 { task.date = date(atMinutes: start(task) + change) }
                    moving = nil
                    moveY = 0
                }
                isDragging = false
                drops += 1
                if change != 0 { TaskReminders.sync(task) }
            }
    }

    /// Hold the grip for a moment, then drag: a plain swipe that starts on it scrolls the calendar
    /// instead of stretching the task.
    private func resizeGesture(_ task: TaskItem) -> some Gesture {
        LongPressGesture(minimumDuration: 0.2)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space)))
            .onChanged { state in
                guard case .second(true, let drag) = state, let value = drag else { return }
                if resizing != task.persistentModelID {
                    resizing = task.persistentModelID
                    resizeY = 0
                    lastSnap = 0
                    isDragging = true
                    pickups += 1
                }
                resizeY = value.translation.height
                let snapped = snapResize(task)
                if snapped != lastSnap {
                    lastSnap = snapped
                    ticks += 1
                }
            }
            .onEnded { _ in
                guard resizing == task.persistentModelID else { return }
                let change = snapResize(task)
                withAnimation(Self.settle) {
                    if change != 0 { task.durationMinutes = duration(task) + change }
                    resizing = nil
                    resizeY = 0
                }
                isDragging = false
                drops += 1
            }
    }

    // Finger travel kept inside the day, and its snapped equivalent in minutes.

    private func clampedMoveY(_ task: TaskItem) -> CGFloat {
        min(max(moveY, -y(for: start(task))), y(for: 24 * 60 - duration(task) - start(task)))
    }

    private func snapMove(_ task: TaskItem) -> Int {
        let minutes = snap(clampedMoveY(task))
        return min(max(minutes, -start(task)), 24 * 60 - duration(task) - start(task))
    }

    private func clampedResizeY(_ task: TaskItem) -> CGFloat {
        min(max(resizeY, y(for: Self.step - duration(task))), y(for: 24 * 60 - start(task) - duration(task)))
    }

    private func snapResize(_ task: TaskItem) -> Int {
        let minutes = snap(clampedResizeY(task))
        return min(max(minutes, Self.step - duration(task)), 24 * 60 - start(task) - duration(task))
    }

    // MARK: Maths

    private func start(_ task: TaskItem) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: task.date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    private func duration(_ task: TaskItem) -> Int { max(task.durationMinutes, Self.step) }

    private func y(for minutes: Int) -> CGFloat { CGFloat(minutes) / 60 * Self.hourHeight }

    private func snap(_ dy: CGFloat) -> Int {
        let minutes = dy / Self.hourHeight * 60
        return Int((minutes / CGFloat(Self.step)).rounded()) * Self.step
    }

    /// The 15-minute slot a finger at `y` points to, clamped to the day.
    private func minutes(at y: CGFloat) -> Int {
        let raw = Int((y / Self.hourHeight * 60 / CGFloat(Self.step)).rounded(.down)) * Self.step
        return min(max(raw, 0), 24 * 60 - Self.step)
    }

    private func date(atMinutes minutes: Int) -> Date {
        calendar.date(byAdding: .minute, value: minutes, to: calendar.startOfDay(for: day)) ?? day
    }

    private func clock(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60 % 24 == 0 && minutes >= 24 * 60 ? 24 : minutes / 60, minutes % 60)
    }
}

/// Identifies one hour row of one day, so the list can scroll to "today at 14:00".
struct HourID: Hashable {
    let day: Date
    let hour: Int
}
