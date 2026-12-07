import Foundation
import Observation
import UserNotifications

enum FocusPhase: String, Codable, CaseIterable {
    case focus, shortBreak, longBreak

    var isBreak: Bool { self != .focus }

    var title: String {
        switch self {
        case .focus: L("Fokus", "Focus")
        case .shortBreak: L("Kratek odmor", "Short break")
        case .longBreak: L("Dolg odmor", "Long break")
        }
    }
}

/// One planned stretch of the session, used for notifications and the Live Activity.
struct FocusSegment: Equatable {
    let phase: FocusPhase
    let start: Date
    let end: Date
}

/// The pomodoro engine. State is kept as timestamps in UserDefaults, so the
/// timer survives the app being closed; the current phase is always worked out
/// from the clock, never from a ticking counter.
@Observable
final class FocusTimer {
    static let shared = FocusTimer()

    // MARK: Settings

    var focusMinutes: Int { didSet { save(focusMinutes, "focusMinutes"); refreshIdleDuration() } }
    var shortBreakMinutes: Int { didSet { save(shortBreakMinutes, "shortBreakMinutes"); refreshIdleDuration() } }
    var longBreakMinutes: Int { didSet { save(longBreakMinutes, "longBreakMinutes"); refreshIdleDuration() } }
    var roundsBeforeLongBreak: Int { didSet { save(roundsBeforeLongBreak, "rounds") } }
    var dailyGoal: Int { didSet { save(dailyGoal, "dailyGoal") } }
    var autoStartBreaks: Bool { didSet { save(autoStartBreaks, "autoBreaks"); scheduleSideEffects() } }
    var autoStartFocus: Bool { didSet { save(autoStartFocus, "autoFocus"); scheduleSideEffects() } }
    var notificationsOn: Bool { didSet { save(notificationsOn, "notify"); scheduleSideEffects() } }
    var liveActivityOn: Bool { didSet { save(liveActivityOn, "liveActivity"); FocusLiveActivity.sync(self) } }

    // MARK: State

    private(set) var phase: FocusPhase { didSet { save(phase.rawValue, "phase") } }
    /// When the running phase ends; nil while paused or idle.
    private(set) var phaseEnd: Date? { didSet { save(phaseEnd?.timeIntervalSince1970 ?? 0, "phaseEnd") } }
    /// Time left in the current phase while it isn't running.
    private(set) var remainingWhenStopped: TimeInterval { didSet { save(remainingWhenStopped, "remaining") } }
    /// Whether a session has been started (as opposed to idle).
    private(set) var sessionActive: Bool { didSet { save(sessionActive, "active") } }
    /// Focus rounds finished since the last long break.
    private(set) var roundsInCycle: Int { didSet { save(roundsInCycle, "roundsInCycle") } }
    /// Focus rounds finished today.
    private(set) var completedToday: Int { didSet { save(completedToday, "today") } }
    private var todayStamp: Double { didSet { save(todayStamp, "todayStamp") } }

    private let defaults = UserDefaults.standard

    private init() {
        let d = UserDefaults.standard
        func int(_ key: String, _ fallback: Int) -> Int { d.object(forKey: "focus." + key) as? Int ?? fallback }
        func bool(_ key: String, _ fallback: Bool) -> Bool { d.object(forKey: "focus." + key) as? Bool ?? fallback }
        func double(_ key: String) -> Double { d.double(forKey: "focus." + key) }

        focusMinutes = int("focusMinutes", 25)
        shortBreakMinutes = int("shortBreakMinutes", 5)
        longBreakMinutes = int("longBreakMinutes", 15)
        roundsBeforeLongBreak = int("rounds", 4)
        dailyGoal = int("dailyGoal", 8)
        autoStartBreaks = bool("autoBreaks", true)
        autoStartFocus = bool("autoFocus", false)
        notificationsOn = bool("notify", true)
        liveActivityOn = bool("liveActivity", true)

        phase = FocusPhase(rawValue: d.string(forKey: "focus.phase") ?? "") ?? .focus
        let end = double("phaseEnd")
        phaseEnd = end > 0 ? Date(timeIntervalSince1970: end) : nil
        sessionActive = bool("active", false)
        roundsInCycle = int("roundsInCycle", 0)
        completedToday = int("today", 0)
        todayStamp = double("todayStamp")
        let remaining = double("remaining")
        remainingWhenStopped = remaining > 0 ? remaining : Double(int("focusMinutes", 25) * 60)
    }

    // MARK: Derived

    var isRunning: Bool { phaseEnd != nil }

    func duration(of phase: FocusPhase) -> TimeInterval {
        switch phase {
        case .focus: Double(focusMinutes * 60)
        case .shortBreak: Double(shortBreakMinutes * 60)
        case .longBreak: Double(longBreakMinutes * 60)
        }
    }

    func remaining(at now: Date = .now) -> TimeInterval {
        if let phaseEnd { return max(0, phaseEnd.timeIntervalSince(now)) }
        // Before a session starts, always show the focus length from the settings.
        return sessionActive ? remainingWhenStopped : duration(of: .focus)
    }

    func progress(at now: Date = .now) -> Double {
        let total = duration(of: phase)
        guard total > 0 else { return 0 }
        return min(max(1 - remaining(at: now) / total, 0), 1)
    }

    /// The round shown to the user, 1-based, during focus or the break after it.
    var currentRound: Int {
        let rounds = max(roundsBeforeLongBreak, 1)
        switch phase {
        case .focus: return min(roundsInCycle + 1, rounds)
        case .shortBreak: return max(min(roundsInCycle, rounds), 1)
        case .longBreak: return rounds
        }
    }

    var todayCount: Int {
        Calendar.current.isDateInToday(Date(timeIntervalSince1970: todayStamp)) ? completedToday : 0
    }

    private func phase(after current: FocusPhase, roundsDone: Int) -> FocusPhase {
        guard current == .focus else { return .focus }
        return roundsDone % max(roundsBeforeLongBreak, 1) == 0 ? .longBreak : .shortBreak
    }

    private func autoStarts(_ phase: FocusPhase) -> Bool {
        phase.isBreak ? autoStartBreaks : autoStartFocus
    }

    /// The current segment and the ones that will follow on their own, if nothing is touched.
    func upcomingSegments(limit: Int = 8, from now: Date = .now) -> [FocusSegment] {
        guard let phaseEnd else { return [] }
        var segments = [FocusSegment(phase: phase, start: phaseEnd.addingTimeInterval(-duration(of: phase)), end: phaseEnd)]
        var current = phase
        var rounds = roundsInCycle
        var end = phaseEnd
        while segments.count < limit {
            if current == .focus { rounds += 1 }
            if current == .longBreak { rounds = 0 }
            let next = phase(after: current, roundsDone: rounds)
            guard autoStarts(next) else { break }
            let nextEnd = end.addingTimeInterval(duration(of: next))
            segments.append(FocusSegment(phase: next, start: end, end: nextEnd))
            current = next
            end = nextEnd
        }
        return segments
    }

    /// What comes after the current phase (for labels like "Break at 14:25").
    var nextPhase: FocusPhase {
        phase(after: phase, roundsDone: phase == .focus ? roundsInCycle + 1 : roundsInCycle)
    }

    // MARK: Actions

    func start(now: Date = .now) {
        if !sessionActive {
            sessionActive = true
            phase = .focus
            roundsInCycle = 0
            remainingWhenStopped = duration(of: .focus)
        }
        phaseEnd = now.addingTimeInterval(remainingWhenStopped)
        scheduleSideEffects()
    }

    func pause(now: Date = .now) {
        guard let phaseEnd else { return }
        remainingWhenStopped = max(1, phaseEnd.timeIntervalSince(now))
        self.phaseEnd = nil
        scheduleSideEffects()
    }

    /// Ends the current phase early. A skipped focus moves the cycle on but
    /// doesn't count toward today's total.
    func skip(now: Date = .now) {
        guard sessionActive else { return }
        let wasFocus = phase == .focus
        if wasFocus { roundsInCycle += 1 }
        if phase == .longBreak { roundsInCycle = 0 }
        let next = wasFocus
            ? phase(after: .focus, roundsDone: roundsInCycle)
            : .focus
        moveTo(next, at: now, autoStart: autoStarts(next) && isRunning)
        scheduleSideEffects()
    }

    func stop() {
        sessionActive = false
        phase = .focus
        phaseEnd = nil
        roundsInCycle = 0
        remainingWhenStopped = duration(of: .focus)
        scheduleSideEffects()
    }

    /// Brings the state up to the clock: finishes every phase whose end has passed.
    /// Returns whether anything changed.
    @discardableResult
    func advance(now: Date = .now) -> Bool {
        var changed = false
        while let end = phaseEnd, now >= end {
            changed = true
            if phase == .focus {
                roundsInCycle += 1
                countToday(at: end)
            } else if phase == .longBreak {
                roundsInCycle = 0
            }
            let next = phase(after: phase, roundsDone: roundsInCycle)
            moveTo(next, at: end, autoStart: autoStarts(next))
        }
        if changed { scheduleSideEffects() }
        return changed
    }

    private func moveTo(_ next: FocusPhase, at date: Date, autoStart: Bool) {
        phase = next
        if autoStart {
            phaseEnd = date.addingTimeInterval(duration(of: next))
        } else {
            phaseEnd = nil
            remainingWhenStopped = duration(of: next)
        }
    }

    private func countToday(at date: Date) {
        if Calendar.current.isDate(Date(timeIntervalSince1970: todayStamp), inSameDayAs: date) {
            completedToday += 1
        } else {
            completedToday = 1
            todayStamp = date.timeIntervalSince1970
        }
    }

    /// Settings changes apply right away to a phase that hasn't started yet.
    private func refreshIdleDuration() {
        guard !isRunning, !sessionActive else { return }
        remainingWhenStopped = duration(of: phase)
    }

    /// Applies a preset of focus and break lengths.
    func apply(focus: Int, shortBreak: Int, longBreak: Int) {
        focusMinutes = focus
        shortBreakMinutes = shortBreak
        longBreakMinutes = longBreak
        if !isRunning { remainingWhenStopped = duration(of: phase) }
    }

    // MARK: Side effects

    private func scheduleSideEffects() {
        FocusNotifications.reschedule(for: self)
        FocusLiveActivity.sync(self)
    }

    private func save(_ value: Any, _ key: String) {
        defaults.set(value, forKey: "focus." + key)
    }
}

// MARK: - Notifications at phase boundaries

enum FocusNotifications {
    private static let ids = (0..<10).map { "focus-\($0)" }

    static func reschedule(for timer: FocusTimer) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        guard timer.notificationsOn else { return }

        let segments = timer.upcomingSegments(limit: ids.count)
        for (index, segment) in segments.enumerated() where segment.end > .now {
            let following = index + 1 < segments.count ? segments[index + 1].phase : nil
            let content = UNMutableNotificationContent()
            content.sound = .default
            switch segment.phase {
            case .focus:
                content.title = L("Fokus končan", "Focus done")
                if let following {
                    content.body = L("\(following.title): \(Int(timer.duration(of: following) / 60)) min",
                                     "\(following.title): \(Int(timer.duration(of: following) / 60)) min")
                } else {
                    content.body = L("Odpri aplikacijo in začni odmor", "Open the app to start your break")
                }
            case .shortBreak, .longBreak:
                content.title = L("Odmor končan", "Break over")
                content.body = following != nil
                    ? L("Naslednji fokus se je začel", "The next focus has started")
                    : L("Odpri aplikacijo in začni fokus", "Open the app to start focusing")
            }
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, segment.end.timeIntervalSinceNow), repeats: false)
            let request = UNNotificationRequest(identifier: ids[index], content: content, trigger: trigger)
            Task { try? await center.add(request) }
        }
    }
}
