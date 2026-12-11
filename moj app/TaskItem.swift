import Foundation
import SwiftData
import SwiftUI

/// A task the user schedules on a calendar day.
@Model
final class TaskItem {
    var title: String
    var notes: String
    /// The day (and, if `hasTime`, the time) the task is scheduled for.
    var date: Date
    var hasTime: Bool
    var isDone: Bool
    var colorIndex: Int
    var createdAt: Date
    /// Minutes before the task's start to remind, or `nil` for no reminder.
    /// For tasks without a time, "start" is 9:00 on the task's day.
    var reminderMinutes: Int?
    /// Identifier of the scheduled local notification.
    var reminderID: String?
    /// How long the block is on the day's timetable.
    var durationMinutes: Int = 60

    init(
        title: String,
        notes: String = "",
        date: Date,
        hasTime: Bool = false,
        isDone: Bool = false,
        colorIndex: Int = 0,
        reminderMinutes: Int? = nil
    ) {
        self.title = title
        self.notes = notes
        self.date = date
        self.hasTime = hasTime
        self.isDone = isDone
        self.colorIndex = colorIndex
        self.createdAt = .now
        self.reminderMinutes = reminderMinutes
        self.reminderID = reminderMinutes == nil ? nil : UUID().uuidString
    }

    /// The task's colour; clear means plain Liquid Glass with no tint.
    var color: Color { TaskPalette.color(at: colorIndex) }
    var isClear: Bool { colorIndex == TaskPalette.clearIndex }
    /// For small marks (dots, outlines) that must stay visible even for a clear task.
    var markColor: Color { isClear ? Theme.textMuted : color }

    /// When the reminder should fire, or `nil` if there is none.
    var reminderDate: Date? {
        guard let reminderMinutes else { return nil }
        let start = hasTime
            ? date
            : Calendar.current.date(bySettingHour: ReminderOption.allDayHour, minute: 0, second: 0, of: date) ?? date
        return start.addingTimeInterval(-Double(reminderMinutes) * 60)
    }
}

/// The reminder choices offered in the editor.
enum ReminderOption: Hashable, CaseIterable {
    case none, atStart, minutes5, minutes15, minutes30, hour1, day1

    /// Hour of the day reminders fire for tasks without a time.
    static let allDayHour = 9

    var minutes: Int? {
        switch self {
        case .none: nil
        case .atStart: 0
        case .minutes5: 5
        case .minutes15: 15
        case .minutes30: 30
        case .hour1: 60
        case .day1: 1440
        }
    }

    init(minutes: Int?) {
        self = Self.allCases.first { $0.minutes == minutes } ?? .none
    }

    static func options(hasTime: Bool) -> [ReminderOption] {
        hasTime ? allCases : [.none, .atStart, .day1]
    }

    func label(hasTime: Bool) -> String {
        switch self {
        case .none: L("Brez", "None")
        case .atStart: hasTime ? L("Ob času opravila", "At time of task") : L("Na dan (ob 9h)", "On the day (9 AM)")
        case .minutes5: L("5 minut prej", "5 minutes before")
        case .minutes15: L("15 minut prej", "15 minutes before")
        case .minutes30: L("30 minut prej", "30 minutes before")
        case .hour1: L("1 uro prej", "1 hour before")
        case .day1: hasTime ? L("1 dan prej", "1 day before") : L("Dan prej (ob 9h)", "Day before (9 AM)")
        }
    }
}

enum TaskPalette {
    static let colors: [Color] = [.blue, .purple, .pink, .orange, .green, .teal]

    /// Tasks only: no colour, just Liquid Glass.
    static let clearIndex = 6
    static let taskIndices = Array(colors.indices) + [clearIndex]

    static func color(at index: Int) -> Color {
        if index == clearIndex { return .clear }
        return colors[((index % colors.count) + colors.count) % colors.count]
    }
}

extension TaskItem {
    /// A stable string for drag and drop within the app.
    var dragID: String { "\(createdAt.timeIntervalSinceReferenceDate)" }
}
