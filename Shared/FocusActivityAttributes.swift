#if os(iOS)
import ActivityKit
import Foundation

/// Shared between the app and the widget extension: what the Dynamic Island
/// and Lock Screen show for a focus session. Labels arrive already translated
/// and the accent arrives as RGB, because the extension can't read the app's
/// settings.
nonisolated struct FocusActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {
        /// "Fokus", "Kratek odmor", …
        var phaseTitle: String
        var isBreak: Bool
        /// When the current phase started and ends (for the countdown).
        var phaseStart: Date
        var phaseEnd: Date
        /// Set while paused: the time left, shown frozen.
        var pausedRemaining: Double?
        /// "Krog 2 od 4"
        var roundText: String
        /// The phase that follows, if it starts on its own, so the island can
        /// show it after the current one runs out while the app is asleep.
        var nextTitle: String?
        var nextIsBreak: Bool
        var nextEnd: Date?
        /// "Odmor ob 14:25"
        var nextText: String
        /// Shown when nothing else is planned: "Odpri aplikacijo".
        var idleText: String
    }

    /// Accent color as sRGB components.
    var accentRed: Double
    var accentGreen: Double
    var accentBlue: Double
}
#endif
