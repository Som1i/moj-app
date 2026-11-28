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

    private let defaults = UserDefaults.standard
    static let defaultRadius: Double = 16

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
        cornerRadius = min(max(storedRadius, 8), 24)
        haptics = d.object(forKey: "appearance.haptics") as? Bool ?? true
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
    }

    var accent: Color { accentPreset.color ?? customAccent }

    /// One ease-out curve for every state change, or none when motion is off.
    var animation: Animation? {
        motion == .off ? nil : .timingCurve(0.22, 1, 0.36, 1, duration: 0.35)
    }

    private func key(_ name: String) -> String { "appearance." + name }
    private func save(_ value: String, _ name: String) { defaults.set(value, forKey: key(name)) }
    private func saveColor(_ color: Color) {
        let r = color.resolve(in: EnvironmentValues())
        defaults.set([Double(r.red), Double(r.green), Double(r.blue), Double(r.opacity)], forKey: key("customAccent"))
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

// MARK: - Appearance screen

struct AppearanceView: View {
    @Bindable private var appearance = Appearance.shared
    @State private var previewProgress = 0.6

    var body: some View {
        Form {
            Section {
                preview
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section(L("Barva poudarka", "Accent color")) {
                accentGrid
                if appearance.accentPreset == .custom {
                    ColorPicker(L("Izberi barvo", "Pick a color"), selection: $appearance.customAccent, supportsOpacity: false)
                }
            }

            Section(L("Tema", "Theme")) {
                Picker(L("Način", "Mode"), selection: $appearance.themeMode) {
                    ForEach(ThemeMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Picker(L("Ozadje", "Background"), selection: $appearance.background) {
                    ForEach(BackgroundStyle.allCases) { Text($0.title).tag($0) }
                }
            }

            Section(L("Kartice", "Cards")) {
                Picker(L("Material", "Material"), selection: $appearance.surface) {
                    ForEach(SurfaceStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                VStack(alignment: .leading, spacing: Theme.space2) {
                    HStack {
                        Text(L("Zaobljenost robov", "Corner roundness"))
                        Spacer()
                        Text("\(Int(appearance.cornerRadius))")
                            .font(.stamp())
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Slider(value: $appearance.cornerRadius, in: 8...24, step: 2)
                }
            }

            Section(L("Pisava in grafi", "Type and charts")) {
                Picker(L("Pisava", "Font"), selection: $appearance.font) {
                    ForEach(FontChoice.allCases) { Text($0.title).tag($0) }
                }
                Picker(L("Graf", "Chart"), selection: $appearance.chart) {
                    ForEach(ChartStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Section(L("Gibanje", "Motion")) {
                Picker(L("Animacije", "Animations"), selection: $appearance.motion) {
                    ForEach(MotionStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle(L("Haptični odziv", "Haptics"), isOn: $appearance.haptics)
            }

            Section {
                Button(L("Ponastavi videz", "Reset appearance"), role: .destructive) {
                    withAnimation(appearance.animation) { appearance.reset() }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.base)
        .tint(appearance.accent)
        .navigationTitle(L("Videz", "Appearance"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    /// A small live sample of the current look.
    private var preview: some View {
        VStack(alignment: .leading, spacing: Theme.space3) {
            MetaLabel(L("Predogled", "Preview"))
            Text(Money.format(1240, code: "EUR"))
                .font(.figure(32))
                .foregroundStyle(Theme.textPrimary)
            ProgressBar(progress: previewProgress)
            Button(L("Gumb", "Button")) {
                withAnimation(appearance.animation) { previewProgress = previewProgress > 0.5 ? 0.25 : 0.8 }
            }
            .buttonStyle(.glassProminent)
            .tint(Theme.accent)
            .foregroundStyle(Theme.onAccent)
        }
        .card()
        .background { ScreenBackground().clipShape(.rect(cornerRadius: Theme.cardRadius + 4, style: .continuous)).padding(-8) }
        .padding(8)
    }

    private var accentGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: Theme.space3) {
            ForEach(AccentPreset.allCases) { preset in
                let selected = appearance.accentPreset == preset
                Button {
                    withAnimation(appearance.animation) { appearance.accentPreset = preset }
                } label: {
                    Circle()
                        .fill(preset.color.map { AnyShapeStyle($0) }
                              ?? AnyShapeStyle(AngularGradient(colors: [.red, .yellow, .green, .blue, .purple, .red], center: .center)))
                        .frame(width: 28, height: 28)
                        .overlay {
                            Circle()
                                .strokeBorder(Theme.textPrimary.opacity(selected ? 1 : 0), lineWidth: 2)
                                .padding(-4)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(preset.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.vertical, Theme.space1)
        .haptic(trigger: appearance.accentPreset)
    }
}
