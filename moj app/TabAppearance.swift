import SwiftUI

// Per-tab look: every tab can override any of the shared appearance settings.
// Anything a tab leaves as nil follows the shared ("Vse") value.

// MARK: - Options

enum ButtonLook: String, CaseIterable, Identifiable, Codable {
    case tinted, glass, solid, outline
    var id: String { rawValue }

    var title: String {
        switch self {
        case .tinted: L("Obarvano steklo", "Tinted glass")
        case .glass: "Liquid Glass"
        case .solid: L("Polna barva", "Solid")
        case .outline: L("Obroba", "Outline")
        }
    }
}

enum ButtonTint: String, CaseIterable, Identifiable, Codable {
    case accent, neutral, amber, lime, mint, ocean, violet, sunset, rose, custom
    var id: String { rawValue }

    var title: String {
        switch self {
        case .accent: L("Kot poudarek", "Same as accent")
        case .neutral: L("Nevtralno", "Neutral")
        case .custom: L("Po meri", "Custom")
        default: AccentPreset(rawValue: rawValue)?.title ?? rawValue
        }
    }
}

enum TextSize: String, CaseIterable, Identifiable, Codable {
    case small, standard, large, xlarge
    var id: String { rawValue }

    var title: String {
        switch self {
        case .small: L("Manjše", "Smaller")
        case .standard: L("Privzeto", "Default")
        case .large: L("Večje", "Larger")
        case .xlarge: L("Največje", "Largest")
        }
    }

    var dynamicType: DynamicTypeSize {
        switch self {
        case .small: .small
        case .standard: .large
        case .large: .xLarge
        case .xlarge: .xxLarge
        }
    }
}

extension AccentPreset: Codable {}
extension FontChoice: Codable {}
extension SurfaceStyle: Codable {}
extension BackgroundStyle: Codable {}

struct TabStyle: Codable, Equatable {
    var font: FontChoice?
    var textSize: TextSize?
    var accentPreset: AccentPreset?
    var customAccent: [Double]?
    var buttonLook: ButtonLook?
    var buttonTint: ButtonTint?
    var buttonCustom: [Double]?
    var surface: SurfaceStyle?
    var cornerRadius: Double?
    var background: BackgroundStyle?

    var isEmpty: Bool { self == TabStyle() }
}

// MARK: - Resolving

extension Appearance {
    private func style(_ tab: String?) -> TabStyle? { tab.flatMap { tabStyles[$0] } }

    func font(for tab: String?) -> FontChoice { style(tab)?.font ?? font }
    func textSize(for tab: String?) -> TextSize { style(tab)?.textSize ?? textSize }
    func surface(for tab: String?) -> SurfaceStyle { style(tab)?.surface ?? surface }
    func background(for tab: String?) -> BackgroundStyle { style(tab)?.background ?? background }
    func cornerRadius(for tab: String?) -> Double { style(tab)?.cornerRadius ?? cornerRadius }
    func buttonLook(for tab: String?) -> ButtonLook { style(tab)?.buttonLook ?? buttonLook }

    func accent(for tab: String?) -> Color {
        guard let preset = style(tab)?.accentPreset else { return accent }
        if let color = preset.color { return color }
        return style(tab)?.customAccent.flatMap { Self.color(rgba: $0) } ?? customAccent
    }

    func buttonColor(for tab: String?) -> Color {
        switch style(tab)?.buttonTint ?? buttonTint {
        case .accent: return accent(for: tab)
        case .neutral: return Theme.textPrimary
        case .custom: return style(tab)?.buttonCustom.flatMap { Self.color(rgba: $0) } ?? buttonCustom
        case let tint: return AccentPreset(rawValue: tint.rawValue)?.color ?? accent(for: tab)
        }
    }

    // The tab on screen.
    var currentAccent: Color { accent(for: activeTab) }
    var currentFont: FontChoice { font(for: activeTab) }
    var currentSurface: SurfaceStyle { surface(for: activeTab) }
    var currentBackground: BackgroundStyle { background(for: activeTab) }
    var currentRadius: Double { cornerRadius(for: activeTab) }
    var currentButtonLook: ButtonLook { buttonLook(for: activeTab) }
    var currentButtonColor: Color { buttonColor(for: activeTab) }
    var currentTextSize: TextSize { textSize(for: activeTab) }
}

// MARK: - Buttons

enum AppButtonRole { case primary, secondary }

extension Theme {
    /// Text and icon colour on a primary button in the current look.
    static var onButton: Color {
        let color = Appearance.shared.currentButtonColor
        switch Appearance.shared.currentButtonLook {
        case .tinted, .solid: return color.readableForeground
        case .glass, .outline: return color
        }
    }
}

extension View {
    /// The app's buttons, in the look and colour the current tab chose.
    func appButton(_ role: AppButtonRole, circle: Bool = false) -> some View {
        modifier(AppButton(role: role, circle: circle))
    }

    /// A tab's own font and text size.
    func tabStyled(_ tab: AppTab) -> some View {
        let appearance = Appearance.shared
        return self
            .fontDesign(appearance.font(for: tab.rawValue).design)
            .dynamicTypeSize(appearance.textSize(for: tab.rawValue).dynamicType)
    }
}

private struct AppButton: ViewModifier {
    let role: AppButtonRole
    let circle: Bool

    func body(content: Content) -> some View {
        let look = Appearance.shared.currentButtonLook
        let color = Appearance.shared.currentButtonColor
        switch (role, look) {
        case (.primary, .tinted):
            content.buttonStyle(.glassProminent).tint(color).foregroundStyle(Theme.onButton)
        case (.primary, .glass):
            content.buttonStyle(.glass).tint(color).foregroundStyle(color)
        case (.primary, .solid):
            content.buttonStyle(ShapeButtonStyle(fill: color, stroke: nil, foreground: color.readableForeground, circle: circle))
        case (.primary, .outline):
            content.buttonStyle(ShapeButtonStyle(fill: nil, stroke: color, foreground: color, circle: circle))
        case (.secondary, .tinted), (.secondary, .glass):
            content.buttonStyle(.glass).tint(Theme.textPrimary)
        case (.secondary, .solid):
            content.buttonStyle(ShapeButtonStyle(fill: Theme.raised, stroke: nil, foreground: Theme.textPrimary, circle: circle))
        case (.secondary, .outline):
            content.buttonStyle(ShapeButtonStyle(fill: nil, stroke: Theme.textMuted.opacity(0.5), foreground: Theme.textPrimary, circle: circle))
        }
    }
}

/// A flat capsule (or circle) button: filled, or just a hairline outline.
private struct ShapeButtonStyle: ButtonStyle {
    let fill: Color?
    let stroke: Color?
    let foreground: Color
    let circle: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = circle ? AnyShape(Circle()) : AnyShape(Capsule())
        configuration.label
            .foregroundStyle(foreground)
            .padding(.horizontal, circle ? 10 : 16)
            .padding(.vertical, 10)
            .background {
                if let fill { shape.fill(fill) }
                if let stroke { shape.stroke(stroke, lineWidth: 1.5) }
            }
            .contentShape(shape)
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Theme.quick, value: configuration.isPressed)
    }
}
