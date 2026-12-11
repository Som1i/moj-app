import Observation
import SwiftUI

// MARK: - Options

enum AccentPreset: String, CaseIterable, Identifiable {
    case amber, lime, mint, ocean, violet, sunset, rose, custom

    var id: String { rawValue }

    var color: Color? {
        switch self {
        case .amber: Color(hex: 0xE8A33D)
        case .lime: Color(hex: 0xA3E36B)
        case .mint: Color(hex: 0x5CD6B4)
        case .ocean: Color(hex: 0x4F8EF7)
        case .violet: Color(hex: 0x9B87F5)
        case .sunset: Color(hex: 0xF08A4B)
        case .rose: Color(hex: 0xEC6A8C)
        case .custom: nil
        }
    }

    var title: String {
        switch self {
        case .amber: L("Jantar", "Amber")
        case .lime: L("Limeta", "Lime")
        case .mint: L("Meta", "Mint")
        case .ocean: L("Ocean", "Ocean")
        case .violet: L("Vijolična", "Violet")
        case .sunset: L("Sončni zahod", "Sunset")
        case .rose: L("Vrtnica", "Rose")
        case .custom: L("Po meri", "Custom")
        }
    }
}

enum ThemeMode: String, CaseIterable, Identifiable {
    case dark, light, system
    var id: String { rawValue }

    var title: String {
        switch self {
        case .dark: L("Temno", "Dark")
        case .light: L("Svetlo", "Light")
        case .system: L("Sistemsko", "System")
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }
}

enum FontChoice: String, CaseIterable, Identifiable {
    case standard, rounded, serif, mono
    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: L("Privzeto", "Default")
        case .rounded: L("Zaobljeno", "Rounded")
        case .serif: "Serif"
        case .mono: "Mono"
        }
    }

    var design: Font.Design {
        switch self {
        case .standard: .default
        case .rounded: .rounded
        case .serif: .serif
        case .mono: .monospaced
        }
    }
}

enum SurfaceStyle: String, CaseIterable, Identifiable {
    case glass, solid
    var id: String { rawValue }

    var title: String {
        switch self {
        case .glass: "Liquid Glass"
        case .solid: L("Polno", "Solid")
        }
    }
}

enum BackgroundStyle: String, CaseIterable, Identifiable {
    case ambient, plain
    var id: String { rawValue }

    var title: String {
        switch self {
        case .ambient: L("Sij", "Ambient")
        case .plain: L("Enobarvno", "Plain")
        }
    }
}

enum MotionStyle: String, CaseIterable, Identifiable {
    case smooth, off
    var id: String { rawValue }

    var title: String {
        switch self {
        case .smooth: L("Gladko", "Smooth")
        case .off: L("Izklopljeno", "Off")
        }
    }
}

enum ChartStyle: String, CaseIterable, Identifiable {
    case bars, dots
    var id: String { rawValue }

    var title: String {
        switch self {
        case .bars: L("Stolpci", "Bars")
        case .dots: L("Pike", "Dots")
        }
    }
}

// MARK: - Store

/// The look-and-feel choices. `@Observable`, so any view that reads a value
/// redraws when it changes; each value is saved to UserDefaults.
@Observable
final class Appearance {
    static let shared = Appearance()

    var accentPreset: AccentPreset { didSet { save(accentPreset.rawValue, "accentPreset") } }
    var customAccent: Color { didSet { saveColor(customAccent) } }
    var themeMode: ThemeMode { didSet { save(themeMode.rawValue, "themeMode") } }
    var font: FontChoice { didSet { save(font.rawValue, "font") } }
    var surface: SurfaceStyle { didSet { save(surface.rawValue, "surfaceStyle") } }
    var background: BackgroundStyle { didSet { save(background.rawValue, "backgroundStyle") } }
    var motion: MotionStyle { didSet { save(motion.rawValue, "motion") } }
    var chart: ChartStyle { didSet { save(chart.rawValue, "chart") } }
    var cornerRadius: Double { didSet { defaults.set(cornerRadius, forKey: key("cornerRadius")) } }
    var haptics: Bool { didSet { defaults.set(haptics, forKey: key("haptics")) } }
    var buttonLook: ButtonLook { didSet { save(buttonLook.rawValue, "buttonLook") } }
    var buttonTint: ButtonTint { didSet { save(buttonTint.rawValue, "buttonTint") } }
    var buttonCustom: Color { didSet { defaults.set(Self.rgba(buttonCustom), forKey: key("buttonCustom")) } }
    var textSize: TextSize { didSet { save(textSize.rawValue, "textSize") } }
    /// Each tab's own overrides; anything left out follows the settings above.
    var tabStyles: [String: TabStyle] {
        didSet { defaults.set(try? JSONEncoder().encode(tabStyles), forKey: key("tabStyles")) }
    }
    /// The tab on screen right now (not saved). Theme values resolve against it.
    var activeTab: String?

    // Live motion tuning (see Motion.swift).
    /// 1 = normal; 2 = twice as fast.
    var motionSpeed: Double { didSet { defaults.set(motionSpeed, forKey: key("motionSpeed")) } }
    /// 0 = no overshoot; 0.4 = playful.
    var motionBounce: Double { didSet { defaults.set(motionBounce, forKey: key("motionBounce")) } }
    var entrance: EntranceStyle { didSet { save(entrance.rawValue, "entrance") } }
    /// Seconds between cards as a screen comes in.
    var entranceStagger: Double { didSet { defaults.set(entranceStagger, forKey: key("entranceStagger")) } }
    /// How far a card sinks while pressed (0 = not at all).
    var pressDepth: Double { didSet { defaults.set(pressDepth, forKey: key("pressDepth")) } }
    var countingNumbers: Bool { didSet { defaults.set(countingNumbers, forKey: key("countingNumbers")) } }
    var checkStyle: CheckStyle { didSet { save(checkStyle.rawValue, "checkStyle") } }

    // Section layout per tab: order and hidden ids.
    var sectionOrder: [String: [String]] {
        didSet { defaults.set(try? JSONEncoder().encode(sectionOrder), forKey: key("sectionOrder")) }
    }
    var hiddenSections: [String: [String]] {
        didSet { defaults.set(try? JSONEncoder().encode(hiddenSections), forKey: key("hiddenSections")) }
    }
    /// Library widgets the user placed on each tab (AppWidget raw values).
    var addedWidgets: [String: [String]] {
        didSet { defaults.set(try? JSONEncoder().encode(addedWidgets), forKey: key("addedWidgets")) }
    }
    /// Strength of the background light: 0 = none, 1 = as designed, 2 = double.
    var glowIntensity: Double { didSet { defaults.set(glowIntensity, forKey: key("glowIntensity")) } }
    /// Colour of the background light; nil = the default green.
    var glowColor: Color? {
        didSet {
            if let glowColor { defaults.set(Self.rgba(glowColor), forKey: key("glowColor")) }
            else { defaults.removeObject(forKey: key("glowColor")) }
        }
    }
    var glowColor2: Color? {
        didSet {
            if let glowColor2 { defaults.set(Self.rgba(glowColor2), forKey: key("glowColor2")) }
            else { defaults.removeObject(forKey: key("glowColor2")) }
        }
    }
    /// One light from the top, or a second one from the lower right too.
    var twoGlows: Bool { didSet { defaults.set(twoGlows, forKey: key("twoGlows")) } }
    /// Edit mode: sections wiggle, can be dragged and hidden, the live tuner is open. Not saved.
    var arranging = false

    private let defaults = UserDefaults.standard
    static let defaultRadius: Double = 28

    private init() {
        let d = UserDefaults.standard
        func value<T: RawRepresentable>(_ name: String, _ fallback: T) -> T where T.RawValue == String {
            d.string(forKey: "appearance." + name).flatMap(T.init(rawValue:)) ?? fallback
        }
        accentPreset = value("accentPreset", AccentPreset.amber)
        themeMode = value("themeMode", ThemeMode.dark)
        font = value("font", FontChoice.standard)
        surface = value("surfaceStyle", SurfaceStyle.glass)
        background = value("backgroundStyle", BackgroundStyle.ambient)
        motion = value("motion", MotionStyle.smooth)
        chart = value("chart", ChartStyle.bars)
        let storedRadius = d.object(forKey: "appearance.cornerRadius") as? Double ?? Self.defaultRadius
        cornerRadius = min(max(storedRadius, 8), 32)
        haptics = d.object(forKey: "appearance.haptics") as? Bool ?? true
        buttonLook = value("buttonLook", ButtonLook.tinted)
        buttonTint = value("buttonTint", ButtonTint.accent)
        textSize = value("textSize", TextSize.standard)
        buttonCustom = (d.array(forKey: "appearance.buttonCustom") as? [Double]).flatMap { Self.color(rgba: $0) } ?? Color(hex: 0x4F8EF7)
        func number(_ name: String, _ fallback: Double) -> Double { d.object(forKey: "appearance." + name) as? Double ?? fallback }
        motionSpeed = number("motionSpeed", 1)
        motionBounce = number("motionBounce", 0.12)
        entrance = value("entrance", EntranceStyle.rise)
        entranceStagger = number("entranceStagger", 0.05)
        pressDepth = number("pressDepth", 0.03)
        countingNumbers = d.object(forKey: "appearance.countingNumbers") as? Bool ?? true
        checkStyle = value("checkStyle", CheckStyle.pop)
        func layout(_ name: String) -> [String: [String]] {
            d.data(forKey: "appearance." + name).flatMap { try? JSONDecoder().decode([String: [String]].self, from: $0) } ?? [:]
        }
        glowIntensity = number("glowIntensity", 1)
        glowColor = (d.array(forKey: "appearance.glowColor") as? [Double]).flatMap { Self.color(rgba: $0) }
        glowColor2 = (d.array(forKey: "appearance.glowColor2") as? [Double]).flatMap { Self.color(rgba: $0) }
        twoGlows = d.object(forKey: "appearance.twoGlows") as? Bool ?? false
        sectionOrder = layout("sectionOrder")
        hiddenSections = layout("hiddenSections")
        addedWidgets = layout("addedWidgets")
        tabStyles = d.data(forKey: "appearance.tabStyles")
            .flatMap { try? JSONDecoder().decode([String: TabStyle].self, from: $0) } ?? [:]
        if let rgba = d.array(forKey: "appearance.customAccent") as? [Double], rgba.count == 4 {
            customAccent = Color(.sRGB, red: rgba[0], green: rgba[1], blue: rgba[2], opacity: rgba[3])
        } else {
            customAccent = Color(hex: 0xE8A33D)
        }
    }

    /// Puts every option back to how the app ships.
    func reset() {
        accentPreset = .amber
        themeMode = .dark
        font = .standard
        surface = .glass
        background = .ambient
        motion = .smooth
        chart = .bars
        cornerRadius = Self.defaultRadius
        haptics = true
        buttonLook = .tinted
        buttonTint = .accent
        textSize = .standard
        tabStyles = [:]
        glowIntensity = 1
        glowColor = nil
        glowColor2 = nil
        twoGlows = false
    }

    var accent: Color { accentPreset.color ?? customAccent }

    /// One ease-out curve for every state change, or none when motion is off.
    var animation: Animation? {
        motion == .off ? nil : .spring(duration: 0.35 / motionSpeed, bounce: motionBounce)
    }

    /// Short feedback (presses, toggles): same feel, about half as long.
    var quick: Animation? {
        motion == .off ? nil : .spring(duration: 0.18 / motionSpeed, bounce: motionBounce * 0.6)
    }

    func resetMotion() {
        motion = .smooth
        motionSpeed = 1
        motionBounce = 0.12
        entrance = .rise
        entranceStagger = 0.05
        pressDepth = 0.03
        countingNumbers = true
        checkStyle = .pop
        haptics = true
    }

    private func key(_ name: String) -> String { "appearance." + name }
    private func save(_ value: String, _ name: String) { defaults.set(value, forKey: key(name)) }
    private func saveColor(_ color: Color) {
        defaults.set(Self.rgba(color), forKey: key("customAccent"))
    }

    static func rgba(_ color: Color) -> [Double] {
        let r = color.resolve(in: EnvironmentValues())
        return [Double(r.red), Double(r.green), Double(r.blue), Double(r.opacity)]
    }

    nonisolated static func color(rgba: [Double]) -> Color? {
        rgba.count == 4 ? Color(.sRGB, red: rgba[0], green: rgba[1], blue: rgba[2], opacity: rgba[3]) : nil
    }
}

extension Color {
    /// Near-black or white, whichever reads better on this color.
    var readableForeground: Color {
        let r = resolve(in: EnvironmentValues())
        let luminance = 0.2126 * Double(r.red) + 0.7152 * Double(r.green) + 0.0722 * Double(r.blue)
        return luminance > 0.45 ? Color(hex: 0x141415) : .white
    }
}
