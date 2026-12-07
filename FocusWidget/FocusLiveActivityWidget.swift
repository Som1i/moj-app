import ActivityKit
import SwiftUI
import WidgetKit

/// The focus timer on the Lock Screen and in the Dynamic Island.
///
/// The countdown is drawn by the system from dates, so it keeps ticking while
/// the app is asleep. When the current phase runs out the content goes stale,
/// and the views switch to the phase that follows (if it starts on its own).
struct FocusLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusActivityAttributes.self) { context in
            LockScreenView(display: Display(context))
                .activityBackgroundTint(Color.black.opacity(0.6))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let display = Display(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Image(systemName: display.icon)
                            .foregroundStyle(display.tint)
                        Text(display.title)
                            .font(.headline)
                            .lineLimit(1)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    display.countdown
                        .font(.system(size: 28, weight: .medium, design: .monospaced))
                        .foregroundStyle(display.tint)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 110, alignment: .trailing)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        display.progress
                        HStack {
                            Text(display.subtitle)
                            Spacer()
                            Text(display.round)
                                .monospacedDigit()
                        }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: display.icon)
                    .foregroundStyle(display.tint)
            } compactTrailing: {
                display.countdown
                    .font(.system(.body, design: .monospaced).weight(.medium))
                    .foregroundStyle(display.tint)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 52)
            } minimal: {
                Image(systemName: display.icon)
                    .foregroundStyle(display.tint)
            }
            .keylineTint(display.tint)
        }
    }
}

// MARK: - What to show

/// Works out which phase to show: the current one, or the next one once the
/// current has run out while the app was asleep.
private struct Display {
    let title: String
    let isBreak: Bool
    let interval: ClosedRange<Date>?
    let pausedRemaining: Double?
    let subtitle: String
    let round: String
    let accent: Color

    init(_ context: ActivityViewContext<FocusActivityAttributes>) {
        let state = context.state
        accent = Color(red: context.attributes.accentRed,
                       green: context.attributes.accentGreen,
                       blue: context.attributes.accentBlue)
        round = state.roundText
        pausedRemaining = state.pausedRemaining

        if state.pausedRemaining == nil, context.isStale || Date.now >= state.phaseEnd {
            if let nextTitle = state.nextTitle, let nextEnd = state.nextEnd, nextEnd > state.phaseEnd {
                title = nextTitle
                isBreak = state.nextIsBreak
                interval = state.phaseEnd...nextEnd
                subtitle = state.nextIsBreak ? state.phaseTitle : state.nextText
            } else {
                title = state.isBreak ? state.phaseTitle : state.phaseTitle
                isBreak = state.isBreak
                interval = nil
                subtitle = state.idleText
            }
        } else {
            title = state.phaseTitle
            isBreak = state.isBreak
            interval = state.phaseStart...max(state.phaseEnd, state.phaseStart.addingTimeInterval(1))
            subtitle = state.nextText
        }
    }

    var tint: Color { isBreak ? Color(red: 0.30, green: 0.80, blue: 0.55) : accent }

    var icon: String { isBreak ? "cup.and.saucer.fill" : "timer" }

    /// A live countdown, a frozen one while paused, or 0:00 when the plan has run out.
    @ViewBuilder var countdown: some View {
        if let pausedRemaining {
            Text(Self.clock(pausedRemaining))
        } else if let interval {
            Text(timerInterval: interval, countsDown: true, showsHours: false)
        } else {
            Text("0:00")
        }
    }

    @ViewBuilder var progress: some View {
        if let interval, pausedRemaining == nil {
            ProgressView(timerInterval: interval, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .tint(tint)
        } else {
            ProgressView(value: 0)
                .tint(tint)
        }
    }

    static func clock(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded(.up)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Lock Screen

private struct LockScreenView: View {
    let display: Display

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label(display.title, systemImage: display.icon)
                    .font(.headline)
                    .foregroundStyle(display.tint)
                Spacer()
                display.countdown
                    .font(.system(size: 34, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 130, alignment: .trailing)
            }
            display.progress
            HStack {
                Text(display.subtitle)
                Spacer()
                Text(display.round).monospacedDigit()
            }
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.7))
        }
        .padding(16)
    }
}
