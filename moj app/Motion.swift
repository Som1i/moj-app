import SwiftUI

// Live-tunable motion: how screens come in, how cards answer a press, how numbers change
// and how a task feels when you tick it. Every value comes from Appearance and can be
// changed while you watch (edit mode's tuner panel).

enum EntranceStyle: String, CaseIterable, Identifiable {
    case rise, fade, scale, none
    var id: String { rawValue }

    var title: String {
        switch self {
        case .rise: L("Dvig", "Rise")
        case .fade: L("Zbledi", "Fade")
        case .scale: L("Povečava", "Scale")
        case .none: L("Brez", "None")
        }
    }
}

enum CheckStyle: String, CaseIterable, Identifiable {
    case pop, ripple, plain
    var id: String { rawValue }

    var title: String {
        switch self {
        case .pop: L("Poskok", "Pop")
        case .ripple: L("Val", "Ripple")
        case .plain: L("Brez", "Plain")
        }
    }
}

extension View {
    /// Digits roll to the new value when it changes, if the user has counting numbers on.
    func counting<V: Equatable>(_ value: V) -> some View {
        let on = Appearance.shared.countingNumbers
        return self
            .contentTransition(on ? .numericText() : .identity)
            .animation(on ? Theme.animation : nil, value: value)
    }
}

/// The round tick for a task: an outline in the task's colour, filled with a check when done,
/// with a pop or a ripple (per the user's setting) at the moment you tick it.
struct CheckCircle: View {
    let done: Bool
    let color: Color
    var size: CGFloat = 24

    /// 1 = finished (invisible); animates 0 → 1 for each ripple.
    @State private var ripple: Double = 1

    var body: some View {
        let style = Appearance.shared.checkStyle
        ZStack {
            Circle().strokeBorder(done ? Theme.accent : color, lineWidth: 1.5)
            if done {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.46, weight: .bold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: size, height: size)
                    .background(Theme.accent, in: .circle)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
            Circle()
                .stroke(Theme.accent, lineWidth: 2)
                .scaleEffect(1 + 1.3 * ripple)
                .opacity((1 - ripple) * 0.8)
                .allowsHitTesting(false)
        }
        .frame(width: size, height: size)
        .keyframeAnimator(initialValue: 1.0, trigger: done) { content, scale in
            content.scaleEffect(style == .pop && done ? scale : 1)
        } keyframes: { _ in
            SpringKeyframe(1.35, duration: 0.14 / Appearance.shared.motionSpeed)
            SpringKeyframe(1.0, duration: 0.3 / Appearance.shared.motionSpeed, spring: .bouncy)
        }
        .animation(Theme.quick, value: done)
        .onChange(of: done) { _, isDone in
            guard isDone, style == .ripple, Appearance.shared.motion != .off else { return }
            ripple = 0
            withAnimation(.easeOut(duration: 0.55 / Appearance.shared.motionSpeed)) { ripple = 1 }
        }
    }
}
