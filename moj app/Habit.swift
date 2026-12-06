import Foundation
import SwiftData
import SwiftUI
import UserNotifications

/// A bad habit the user is staying away from. The clock runs from `startDate`;
/// a reset records the slip, keeps the best streak, and starts the clock again.
@Model
final class Habit {
    var name: String
    var icon: String
    var colorIndex: Int
    /// When the current streak started.
    var startDate: Date
    var createdAt: Date
    /// What one day of the habit used to cost, in the app's currency (0 = not tracked).
    var costPerDay: Double
    /// How many units a day it used to be, e.g. 10 cigarettes (0 = not tracked).
    var unitsPerDay: Double
    /// What a unit is called, e.g. "cigaret".
    var unitName: String
    /// Longest streak before the current one, in seconds.
    var longestStreak: Double
    /// When the user slipped and reset the clock.
    var resetDates: [Date]
    /// Whether to send a notification at each milestone.
    var milestoneAlerts: Bool
    /// Stable identifier for this habit's notifications.
    var notificationID: String

    init(
        name: String,
        icon: String = "nosign",
        colorIndex: Int = 0,
        startDate: Date = .now,
        costPerDay: Double = 0,
        unitsPerDay: Double = 0,
        unitName: String = "",
        milestoneAlerts: Bool = true
    ) {
        self.name = name
        self.icon = icon
        self.colorIndex = colorIndex
        self.startDate = startDate
        self.createdAt = .now
        self.costPerDay = costPerDay
        self.unitsPerDay = unitsPerDay
        self.unitName = unitName
        self.longestStreak = 0
        self.resetDates = []
        self.milestoneAlerts = milestoneAlerts
        self.notificationID = UUID().uuidString
    }

    var color: Color { TaskPalette.color(at: colorIndex) }

    func elapsed(at date: Date = .now) -> TimeInterval {
        max(0, date.timeIntervalSince(startDate))
    }

    func days(at date: Date = .now) -> Double { elapsed(at: date) / 86_400 }

    func moneySaved(at date: Date = .now) -> Double { days(at: date) * costPerDay }

    func unitsAvoided(at date: Date = .now) -> Double { days(at: date) * unitsPerDay }

    func bestStreak(at date: Date = .now) -> TimeInterval { max(longestStreak, elapsed(at: date)) }

    /// The user slipped: remember it and start counting again from now.
    func reset(at date: Date = .now) {
        longestStreak = max(longestStreak, elapsed(at: date))
        resetDates.append(date)
        startDate = date
    }
}

// MARK: - Milestones

enum HabitMilestone {
    /// Milestones in seconds: 1, 3 days; 1, 2 weeks; 1, 3, 6 months; then every year.
    static func all(upTo elapsed: TimeInterval) -> [TimeInterval] {
        let day: TimeInterval = 86_400
        var list: [TimeInterval] = [1, 3, 7, 14, 30, 90, 182, 365].map { $0 * day }
        var year = 2
        while (list.last ?? 0) <= elapsed + 365 * day {
            list.append(Double(year) * 365 * day)
            year += 1
        }
        return list
    }

    /// The next milestone ahead of `elapsed`, and the one before it (or 0).
    static func next(after elapsed: TimeInterval) -> (previous: TimeInterval, next: TimeInterval) {
        let list = all(upTo: elapsed)
        let next = list.first { $0 > elapsed } ?? list.last!
        let previous = list.last { $0 <= elapsed } ?? 0
        return (previous, next)
    }

    static func title(_ seconds: TimeInterval) -> String {
        let days = Int((seconds / 86_400).rounded())
        switch days {
        case 1: return L("1 dan", "1 day")
        case 3: return L("3 dni", "3 days")
        case 7: return L("1 teden", "1 week")
        case 14: return L("2 tedna", "2 weeks")
        case 30: return L("1 mesec", "1 month")
        case 90: return L("3 mesece", "3 months")
        case 182: return L("6 mesecev", "6 months")
        default:
            let years = max(1, days / 365)
            if years == 1 { return L("1 leto", "1 year") }
            let slovenian: String
            switch years % 100 {
            case 2: slovenian = "\(years) leti"
            case 3, 4: slovenian = "\(years) leta"
            default: slovenian = "\(years) let"
            }
            return L(slovenian, "\(years) years")
        }
    }
}

// MARK: - Presets

/// Quick starting points; every field stays editable.
struct HabitPreset: Identifiable {
    let id: String
    let name: String
    let icon: String
    let colorIndex: Int
    let unitsPerDay: Double
    let unitName: String
    let costPerDay: Double

    static var all: [HabitPreset] {
        [
            HabitPreset(id: "smoking", name: L("Kajenje", "Smoking"), icon: "flame", colorIndex: 3,
                        unitsPerDay: 10, unitName: L("cigaret", "cigarettes"), costPerDay: 3),
            HabitPreset(id: "alcohol", name: L("Alkohol", "Alcohol"), icon: "wineglass", colorIndex: 1,
                        unitsPerDay: 2, unitName: L("pijač", "drinks"), costPerDay: 6),
            HabitPreset(id: "sugar", name: L("Sladkarije", "Sweets"), icon: "birthday.cake", colorIndex: 2,
                        unitsPerDay: 2, unitName: L("sladkarij", "sweets"), costPerDay: 2),
            HabitPreset(id: "social", name: L("Družbena omrežja", "Social media"), icon: "iphone", colorIndex: 0,
                        unitsPerDay: 2, unitName: L("ur", "hours"), costPerDay: 0),
            HabitPreset(id: "fastfood", name: L("Hitra hrana", "Fast food"), icon: "takeoutbag.and.cup.and.straw", colorIndex: 4,
                        unitsPerDay: 1, unitName: L("obrokov", "meals"), costPerDay: 8),
        ]
    }

    static let icons = [
        "nosign", "flame", "wineglass", "cup.and.saucer", "birthday.cake", "takeoutbag.and.cup.and.straw",
        "iphone", "tv", "gamecontroller", "cart", "dice", "pills",
        "bolt", "moon.zzz", "hand.raised", "leaf",
    ]
}

// MARK: - Milestone notifications

enum HabitReminders {
    private static let maxPerHabit = 6

    private static func ids(for habit: Habit) -> [String] {
        (0..<maxPerHabit).map { "habit-\(habit.notificationID)-\($0)" }
    }

    static func cancel(_ habit: Habit) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids(for: habit))
    }

    /// Schedules the next few milestones of the current streak (or clears them).
    static func sync(_ habit: Habit) {
        cancel(habit)
        guard habit.milestoneAlerts else { return }

        let elapsed = habit.elapsed()
        let upcoming = HabitMilestone.all(upTo: elapsed + 400 * 86_400)
            .filter { $0 > elapsed }
            .prefix(maxPerHabit)

        for (index, milestone) in upcoming.enumerated() {
            let fireDate = habit.startDate.addingTimeInterval(milestone)
            let content = UNMutableNotificationContent()
            content.title = L("\(HabitMilestone.title(milestone)) brez: \(habit.name)",
                              "\(HabitMilestone.title(milestone)) without: \(habit.name)")
            content.body = L("Nov mejnik dosežen, kar tako naprej", "New milestone reached, keep going")
            content.sound = .default

            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let request = UNNotificationRequest(
                identifier: ids(for: habit)[index],
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            )
            Task { try? await UNUserNotificationCenter.current().add(request) }
        }
    }
}

// MARK: - Formatting

enum StreakFormat {
    /// Days, hours, minutes and seconds of a streak.
    static func parts(_ interval: TimeInterval) -> (days: Int, hours: Int, minutes: Int, seconds: Int) {
        let s = max(0, Int(interval))
        return (s / 86_400, (s % 86_400) / 3600, (s % 3600) / 60, s % 60)
    }

    /// "12 d 4 h", "3 h 20 min", "45 min".
    static func short(_ interval: TimeInterval) -> String {
        let p = parts(interval)
        if p.days > 0 { return "\(p.days) d \(p.hours) h" }
        if p.hours > 0 { return "\(p.hours) h \(p.minutes) min" }
        return "\(p.minutes) min"
    }
}
