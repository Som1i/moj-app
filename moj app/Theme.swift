import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// Design rules follow unslop by Damir Sokolovsky (@heydamir), CC BY 4.0.
// Quiet graphite chrome, one accent used rarely, figures stamped like a timesheet.

// MARK: - Colors & tokens

enum Theme {
    // Graphite neutral ramp.
    static let base = Color(hex: 0xFAFAFA, dark: 0x141415)
    static let card = Color(hex: 0xFFFFFF, dark: 0x19191B)
    static let raised = Color(hex: 0xF4F4F5, dark: 0x232325)
    static let hairline = Color.primary.opacity(0.08)

    // Three text roles.
    static let textPrimary = Color(hex: 0x171717, dark: 0xEDEDED)
    static let textSecondary = Color(hex: 0x525252, dark: 0xA1A1A6)
    static let textMuted = Color(hex: 0x737373, dark: 0x85858B)

    // Semantic colors, only for meaning.
    static let positive = Color(hex: 0x16A34A, dark: 0x4CC38A)
    static let negative = Color(hex: 0xDC2626, dark: 0xE5484D)

    /// The single accent: primary action, the selection and the one key figure.
    static var accent: Color { Appearance.shared.accent }
    static var onAccent: Color { accent.readableForeground }

    /// Card radius from the user's setting; controls and rows derive from it.
    static var cardRadius: CGFloat { CGFloat(Appearance.shared.cornerRadius) }
    static var rowRadius: CGFloat { max(cardRadius - 4, 8) }

    /// One easing curve everywhere, or none when motion is off.
    static var animation: Animation? { Appearance.shared.animation }
    static var quick: Animation? { Appearance.shared.motion == .off ? nil : .timingCurve(0.22, 1, 0.36, 1, duration: 0.16) }

    // 4-point spacing scale.
    static let space1: CGFloat = 4
    static let space2: CGFloat = 8
    static let space3: CGFloat = 12
    static let space4: CGFloat = 16
    static let space5: CGFloat = 20
    static let space6: CGFloat = 24
    static let space8: CGFloat = 32
}

extension Color {
    init(light: Color, dark: Color) {
        #if canImport(UIKit)
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light) })
        #else
        self = light
        #endif
    }

    init(hex: UInt32, dark: UInt32) {
        self.init(light: Color(hex: hex), dark: Color(hex: dark))
    }

    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

// MARK: - Typography

extension Font {
    /// Figures in the interface font with tabular digits.
    static func figure(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: Appearance.shared.font.design).monospacedDigit()
    }

    /// The signature: times, amounts in lists and counts, set like a timesheet stamp.
    static func stamp(_ size: CGFloat = 13, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

/// A small sentence-case label in the secondary text role.
struct MetaLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Theme.textSecondary)
    }
}

extension String {
    /// Uppercases only the first letter ("sobota, 28. november" → "Sobota, 28. november").
    var capitalizedFirst: String {
        prefix(1).uppercased() + dropFirst()
    }
}

// MARK: - Surfaces

extension View {
    /// A padded content card: a quiet raised surface with a hairline.
    func card(padding: CGFloat = Theme.space5) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface()
    }

    /// The card surface without padding or sizing: translucent Liquid Glass over
    /// the backdrop, or a solid graphite card, per the user's setting.
    func surface(cornerRadius: CGFloat? = nil) -> some View {
        modifier(Surface(cornerRadius: cornerRadius ?? Theme.cardRadius))
    }
}

private struct Surface: ViewModifier {
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        switch Appearance.shared.surface {
        case .glass:
            content.glassEffect(.regular, in: shape)
        case .solid:
            content
                .background(Theme.card, in: shape)
                .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 1))
        }
    }
}

/// The page canvas. "Ambient" lets the accent light the bottom of the screen
/// softly, so the glass cards have something to refract; it never moves.
struct ScreenBackground: View {
    var body: some View {
        ZStack {
            Theme.base
            if Appearance.shared.background == .ambient {
                GeometryReader { proxy in
                    let w = proxy.size.width, h = proxy.size.height
                    ZStack {
                        RadialGradient(colors: [Theme.accent.opacity(0.32), .clear],
                                       center: UnitPoint(x: 0.3, y: 1.0), startRadius: 0, endRadius: h * 0.75)
                        RadialGradient(colors: [Theme.accent.opacity(0.12), .clear],
                                       center: UnitPoint(x: 1.0, y: 0.0), startRadius: 0, endRadius: w * 0.9)
                    }
                }
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - App-wide styling

extension View {
    /// Applies the user's theme mode, font, accent and language. Used on the root
    /// view and on every sheet, since sheets don't inherit a preferred color scheme.
    func themed() -> some View {
        self
            .tint(Theme.accent)
            .environment(\.locale, Loc.shared.locale)
            .fontDesign(Appearance.shared.font.design)
            .preferredColorScheme(Appearance.shared.themeMode.colorScheme)
    }
}

// MARK: - Motion

/// The one entrance: a short fade and rise for the main content, lightly staggered.
struct AppearEffect: ViewModifier {
    let index: Int
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 8)
            .onAppear {
                guard !shown else { return }
                if let animation = Theme.animation {
                    withAnimation(animation.delay(Double(min(index, 5)) * 0.05)) { shown = true }
                } else {
                    shown = true
                }
            }
    }
}

extension View {
    func appearEffect(_ index: Int) -> some View { modifier(AppearEffect(index: index)) }

    /// Haptic tap when `trigger` changes, if the user has haptics on.
    func haptic<T: Equatable>(_ feedback: SensoryFeedback = .selection, trigger: T) -> some View {
        sensoryFeedback(feedback, trigger: trigger) { _, _ in Appearance.shared.haptics }
    }
}

/// A tiny scale down while pressed.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(Theme.quick, value: configuration.isPressed)
    }
}

// MARK: - Small components

/// A change with what it compares to, in the semantic color.
struct ChangeText: View {
    let change: Double?
    let comparedTo: String

    var body: some View {
        if let change {
            let up = change >= 0
            HStack(spacing: Theme.space1) {
                Text("\(up ? "+" : "−")\(abs(change).formatted(.percent.precision(.fractionLength(0)).locale(Loc.locale)))")
                    .font(.stamp(13, weight: .medium))
                    .foregroundStyle(up ? Theme.positive : Theme.negative)
                Text(comparedTo)
                    .font(.footnote)
                    .foregroundStyle(Theme.textMuted)
            }
        }
    }
}

/// A single goal: a thin bar on the raised track.
struct ProgressBar: View {
    let progress: Double

    var body: some View {
        let clamped = min(max(progress, 0), 1)
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.10))
                Capsule().fill(Theme.accent)
                    .frame(width: clamped > 0 ? max(proxy.size.width * clamped, 4) : 0)
            }
        }
        .frame(height: 4)
        .animation(Theme.animation, value: clamped)
    }
}

// MARK: - Chart

/// Earnings per bucket, as bars or dot columns per the user's setting. One
/// accent: the selected bucket, or the best one. Everything else is neutral.
struct EarningsChart: View {
    let values: [Double]
    @Binding var selectedIndex: Int?
    var labels: [Int: String] = [:]
    private let rows = 12

    var body: some View {
        let maxValue = max(values.max() ?? 0, 0.0001)
        let active = selectedIndex ?? values.indices.max(by: { values[$0] < values[$1] })
        let style = Appearance.shared.chart

        VStack(spacing: Theme.space2) {
            GeometryReader { proxy in
                let count = max(values.count, 1)
                let column = proxy.size.width / CGFloat(count)

                ZStack(alignment: .bottom) {
                    // Muted grid behind bars; dots are their own grid.
                    if style == .bars {
                        VStack(spacing: 0) {
                            ForEach(0..<4) { _ in
                                Rectangle().fill(Theme.hairline).frame(height: 1)
                                Spacer(minLength: 0)
                            }
                            Rectangle().fill(Theme.hairline).frame(height: 1)
                        }
                    }

                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(values.indices, id: \.self) { index in
                            let fraction = values[index] / maxValue
                            let isActive = index == active && values[index] > 0
                            Group {
                                switch style {
                                case .bars:
                                    bar(fraction: fraction, active: isActive,
                                        width: max(min(column * 0.6, 24), 2), height: proxy.size.height)
                                case .dots:
                                    dots(fraction: fraction, active: isActive,
                                         size: min(column * 0.5, proxy.size.height / CGFloat(rows) * 0.6, 6))
                                }
                            }
                            .frame(width: column)
                            .contentShape(.rect)
                            .onTapGesture {
                                withAnimation(Theme.quick) {
                                    selectedIndex = selectedIndex == index ? nil : index
                                }
                            }
                        }
                    }
                    .animation(Theme.animation, value: values)
                }
            }

            if !labels.isEmpty {
                GeometryReader { proxy in
                    let column = proxy.size.width / CGFloat(max(values.count, 1))
                    ForEach(labels.sorted(by: { $0.key < $1.key }), id: \.key) { index, text in
                        Text(text)
                            .font(.stamp(11))
                            .foregroundStyle(Theme.textMuted)
                            .fixedSize()
                            .position(x: column * (CGFloat(index) + 0.5), y: 6)
                    }
                }
                .frame(height: 12)
            }
        }
        .haptic(trigger: selectedIndex)
    }

    private func bar(fraction: Double, active: Bool, width: CGFloat, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3, style: .continuous)
                .fill(active ? Theme.accent : Theme.textMuted.opacity(fraction > 0 ? 0.45 : 0))
                .frame(width: width, height: fraction > 0 ? max(height * fraction, 2) : 0)
        }
    }

    private func dots(fraction: Double, active: Bool, size: CGFloat) -> some View {
        let filled = fraction <= 0 ? 0 : max(1, Int((fraction * Double(rows)).rounded()))
        return VStack(spacing: 0) {
            ForEach(0..<rows, id: \.self) { row in
                let level = rows - row
                Circle()
                    .fill(level <= filled
                          ? (active ? Theme.accent : Theme.textMuted.opacity(0.45))
                          : Theme.hairline)
                    .frame(width: size, height: size)
                    .frame(maxHeight: .infinity)
            }
        }
    }
}
