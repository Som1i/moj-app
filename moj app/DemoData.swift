#if DEBUG
import SwiftData
import SwiftUI

/// Made-up data for every tab, so each screen has something to show while testing.
/// Runs once (debug builds only); every demo item carries the note or tag "demo".
enum DemoData {
    static let seededKey = "demo.allSeeded"

    @MainActor
    static func seedIfNeeded(in context: ModelContext) {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: seededKey) else { return }
        defaults.set(true, forKey: seededKey)

        let calendar = Loc.calendar
        let today = calendar.startOfDay(for: .now)
        func day(_ offset: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            let base = calendar.date(byAdding: .day, value: offset, to: today) ?? today
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: base) ?? base
        }

        // Tasks: today, a few overdue, a few later (the calendar adds its own week of demo tasks too).
        let tasks: [(String, Int, Int?, Int, Bool)] = [
            ("Odgovori na maile", 0, 8, 4, true),
            ("Stand-up z ekipo", 0, 10, 0, false),
            ("Pripravi predstavitev", 0, 14, 1, false),
            ("Kupi darilo za mamo", 0, nil, 3, false),
            ("Pokliči zobozdravnika", 0, nil, 2, false),
            ("Plačaj položnico za elektriko", -2, nil, 3, false),
            ("Pošlji račun stranki", -1, nil, 0, false),
            ("Rezerviraj letalske karte", 3, nil, 5, false),
            ("Rojstni dan Luka", 5, 19, 2, false),
        ]
        for (title, offset, hour, color, done) in tasks {
            let task = TaskItem(title: title, notes: "demo", date: hour.map { day(offset, $0) } ?? day(offset, 0),
                                hasTime: hour != nil, isDone: done, colorIndex: color)
            context.insert(task)
        }

        // Earnings: working days of the last two weeks.
        let rate = UserDefaults.standard.object(forKey: WorkTimer.rateKey) as? Double ?? WorkTimer.defaultRate
        for offset in -13...0 {
            let date = day(offset, 9)
            guard !calendar.isDateInWeekend(date) else { continue }
            let hours = [3.5, 5, 6, 4, 7.5, 2.5][abs(offset) % 6]
            let start = day(offset, 9, abs(offset) % 2 * 30)
            context.insert(WorkSession(start: start, end: start.addingTimeInterval(hours * 3600), rate: rate, note: "demo"))
        }

        // Habits being quit.
        context.insert(Habit(name: L("Kajenje", "Smoking"), icon: "smoke", colorIndex: 3,
                             startDate: day(-23, 8), costPerDay: 6, unitsPerDay: 10, unitName: L("cigaret", "cigarettes")))
        context.insert(Habit(name: L("Sladkarije", "Sweets"), icon: "birthday.cake", colorIndex: 2,
                             startDate: day(-9, 20), costPerDay: 2.5))
        context.insert(Habit(name: "Doomscrolling", icon: "iphone", colorIndex: 0, startDate: day(-4, 22)))

        // Mind: two spaces with links and notes.
        let ideas = MindSpace(name: L("Ideje", "Ideas"), icon: "lightbulb")
        let reading = MindSpace(name: L("Branje", "Reading"), icon: "book")
        context.insert(ideas)
        context.insert(reading)
        let items: [(MindItem.Kind, String, String, MindSpace, Int)] = [
            (.link, "https://www.nngroup.com/articles/ten-usability-heuristics/", "10 usability heuristics", reading, 0),
            (.link, "https://developer.apple.com/design/human-interface-guidelines/", "Human Interface Guidelines", reading, -2),
            (.note, "", L("App za sledenje vode z widgetom", "Water tracking app with a widget"), ideas, -1),
            (.note, "", L("Vikend na Pohorju v januarju", "A weekend trip in January"), ideas, -4),
            (.link, "https://www.paulgraham.com/hwh.html", "How to Work Hard", reading, -6),
        ]
        for (kind, url, title, space, offset) in items {
            let item = MindItem(kind: kind, url: url, title: title, tags: ["demo"], space: space)
            item.createdAt = day(offset, 12)
            context.insert(item)
        }

        // A week of timed tasks so the timetable has something to play with.
        let plan: [(day: Int, hour: Int, minute: Int, length: Int, title: String, color: Int)] = [
            (0, 7, 0, 45, "Jutranji tek", 4), (0, 9, 0, 120, "Fokus: projekt", 1), (0, 12, 30, 60, "Kosilo z Ano", 3),
            (0, 18, 0, 90, "Telovadnica", 0), (0, 21, 0, 30, "Branje", 5),
            (1, 8, 30, 30, "Zajtrk in plan dneva", 5), (1, 10, 0, 60, "Sestanek s stranko", 2), (1, 10, 30, 45, "Klic z mentorjem", 1),
            (1, 15, 0, 45, "Zobozdravnik", 3), (1, 19, 0, 120, "Kino", 2),
            (2, 6, 30, 60, "Plavanje", 4), (2, 13, 0, 180, "Delo na aplikaciji", 1), (2, 20, 0, 60, "Večerja z družino", 3),
            (3, 9, 0, 90, "Izpit", 0), (3, 17, 30, 90, "Nogomet", 4),
            (4, 11, 0, 60, "Frizer", 2), (4, 22, 0, 120, "Zabava", 2),
            (5, 10, 0, 240, "Izlet v hribe", 4),
            (6, 9, 30, 60, "Tedenski pregled", 5), (6, 16, 0, 90, "Kuhanje za teden", 3),
        ]
        for item in plan {
            guard let base = calendar.date(byAdding: .day, value: item.day, to: today),
                  let date = calendar.date(bySettingHour: item.hour, minute: item.minute, second: 0, of: base) else { continue }
            let task = TaskItem(title: item.title, notes: "demo", date: date, hasTime: true, colorIndex: item.color)
            task.durationMinutes = item.length
            context.insert(task)
        }

        // Training: three finished workouts this week and last.
        func entry(_ id: String, _ order: Int, _ reps: Int, _ weight: Double, sets: Int = 3) -> WorkoutEntry? {
            guard let info = ExerciseLibrary.byID[id] else { return nil }
            let logs = (0..<sets).map { _ -> SetLog in
                var set = SetLog(reps: reps, weight: weight)
                set.done = true
                return set
            }
            return WorkoutEntry(id: info.id, name: info.name, order: order, sets: logs)
        }
        let plans: [(String, Int, [(String, Int, Double)])] = [
            ("Push", -1, [("0025", 8, 60), ("0662", 15, 0)]),
            (L("Noge", "Legs"), -3, [("0043", 8, 80), ("0032", 5, 100)]),
            ("Pull", -6, [("0198", 10, 50), ("0652", 8, 0), ("0294", 12, 12)]),
        ]
        for (title, offset, exercises) in plans {
            let workout = Workout(title: title, date: day(offset, 18))
            workout.notes = "demo"
            workout.finishedAt = day(offset, 19, 5)
            context.insert(workout)
            for (index, plan) in exercises.enumerated() {
                if let entry = entry(plan.0, index, plan.1, plan.2) {
                    entry.workout = workout
                    context.insert(entry)
                }
            }
        }

        try? context.save()
    }
}
#endif
