import Foundation
import SwiftUI
#if os(iOS)
import ActivityKit
#endif

/// Starts, updates and ends the focus Live Activity (Dynamic Island and Lock Screen).
///
/// It is only touched on real changes: a phase change, pause, resume, skip or
/// stop. The countdown itself is drawn by the system from the phase's end date.
/// The phase that follows is scheduled ahead as its own Live Activity, so the
/// island switches to the break (or the next focus) on time even while the app
/// is asleep.
#if os(iOS)
enum FocusLiveActivity {
    private typealias FocusActivity = Activity<FocusActivityAttributes>
    private typealias State = FocusActivityAttributes.ContentState

    static func sync(_ timer: FocusTimer) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        guard timer.liveActivityOn, timer.sessionActive else {
            endAll()
            return
        }

        let now = Date.now
        let segments = timer.upcomingSegments(limit: 3, from: now)
        let current = contentState(for: timer, segments: segments, index: 0, now: now)
        let currentContent = ActivityContent(state: current, staleDate: timer.isRunning ? current.phaseEnd : nil)

        // Keep one live activity for the current phase: the one already showing
        // this phase if there is one, otherwise the first; end the rest.
        let live = FocusActivity.activities.filter { $0.activityState == .active || $0.activityState == .stale }
        let keep = live.first { abs($0.content.state.phaseEnd.timeIntervalSince(current.phaseEnd)) < 2 } ?? live.first
        for activity in live where activity.id != keep?.id {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        if let keep {
            Task { await keep.update(currentContent) }
        } else {
            _ = try? FocusActivity.request(attributes: attributes(), content: currentContent, pushType: nil)
        }

        // Replace the scheduled next phase.
        for activity in FocusActivity.activities where activity.activityState == .pending {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        if timer.isRunning, segments.count > 1 {
            let next = contentState(for: timer, segments: segments, index: 1, now: now)
            let alert = AlertConfiguration(
                title: "\(next.phaseTitle)",
                body: "\(next.nextText)",
                sound: .default
            )
            _ = try? FocusActivity.request(
                attributes: attributes(),
                content: ActivityContent(state: next, staleDate: next.phaseEnd),
                pushType: nil,
                style: .standard,
                alertConfiguration: alert,
                start: segments[1].start
            )
        }
    }

    /// Ends activities left over from an earlier run if no session is going.
    static func cleanUpAtLaunch(_ timer: FocusTimer) {
        if !timer.sessionActive || !timer.liveActivityOn {
            endAll()
        } else {
            sync(timer)
        }
    }

    private static func endAll() {
        for activity in FocusActivity.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    private static func attributes() -> FocusActivityAttributes {
        let resolved = Theme.accent.resolve(in: EnvironmentValues())
        return FocusActivityAttributes(
            accentRed: Double(resolved.red),
            accentGreen: Double(resolved.green),
            accentBlue: Double(resolved.blue)
        )
    }

    /// The content for segment `index` of the plan (0 = the current phase).
    private static func contentState(for timer: FocusTimer, segments: [FocusSegment], index: Int, now: Date) -> State {
        let rounds = max(timer.roundsBeforeLongBreak, 1)
        let locale = Loc.locale

        let phase: FocusPhase
        let start: Date
        let end: Date
        if index < segments.count {
            phase = segments[index].phase
            start = segments[index].start
            end = segments[index].end
        } else {
            // Paused or waiting: no running segment.
            phase = timer.phase
            end = now.addingTimeInterval(timer.remaining(at: now))
            start = end.addingTimeInterval(-timer.duration(of: phase))
        }

        // The round shown: the current one, moved on for a focus that follows a break.
        var round = timer.currentRound
        if index > 0, phase == .focus {
            let afterLongBreak = timer.phase == .longBreak || segments.prefix(index).contains { $0.phase == .longBreak }
            round = afterLongBreak ? 1 : min(round + 1, rounds)
        }

        let following: FocusPhase
        if index + 1 < segments.count {
            following = segments[index + 1].phase
        } else if index == 0 {
            following = timer.nextPhase
        } else {
            following = phase == .focus ? .shortBreak : .focus
        }
        let time = end.formatted(.dateTime.hour().minute().locale(locale))
        let nextText: String
        if index == 0 && !timer.isRunning {
            nextText = L("Na pavzi", "Paused")
        } else if phase == .focus {
            nextText = L("\(following.title) ob \(time)", "\(following.title) at \(time)")
        } else {
            nextText = L("Fokus ob \(time)", "Focus at \(time)")
        }

        let after = index + 1 < segments.count ? segments[index + 1] : nil
        return State(
            phaseTitle: phase.title,
            isBreak: phase.isBreak,
            phaseStart: start,
            phaseEnd: end,
            pausedRemaining: index == 0 && !timer.isRunning ? timer.remaining(at: now) : nil,
            roundText: L("Krog \(round) od \(rounds)", "Round \(round) of \(rounds)"),
            nextTitle: after?.phase.title,
            nextIsBreak: after?.phase.isBreak ?? false,
            nextEnd: after?.end,
            nextText: nextText,
            idleText: L("Odpri aplikacijo za nadaljevanje", "Open the app to continue")
        )
    }
}
#else
enum FocusLiveActivity {
    static func sync(_ timer: FocusTimer) {}
    static func cleanUpAtLaunch(_ timer: FocusTimer) {}
}
#endif
