import Foundation
import Observation

/// The app's language setting.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, sl, en

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: L("Sistemski", "System")
        case .sl: "Slovenščina"
        case .en: "English"
        }
    }
}

/// In-app language switching between Slovenian and English.
///
/// Views read the language through `L(_:_:)` and `Loc.locale`. Because this is
/// `@Observable`, every view that read it redraws as soon as the language changes,
/// without restarting the app.
@Observable
final class Loc {
    static let shared = Loc()
    private static let key = "appLanguage"

    var preference: AppLanguage {
        didSet { UserDefaults.standard.set(preference.rawValue, forKey: Self.key) }
    }

    private init() {
        preference = AppLanguage(rawValue: UserDefaults.standard.string(forKey: Self.key) ?? "") ?? .system
    }

    /// Whether the app is currently showing Slovenian.
    var isSlovenian: Bool {
        switch preference {
        case .sl: true
        case .en: false
        case .system: Locale.preferredLanguages.first?.hasPrefix("sl") ?? false
        }
    }

    /// Locale for dates and numbers: the chosen language, keeping the device's region.
    var locale: Locale {
        let language = isSlovenian ? "sl" : "en"
        if let region = Locale.current.region?.identifier {
            return Locale(identifier: "\(language)_\(region)")
        }
        return Locale(identifier: language)
    }

    var calendar: Calendar {
        var calendar = Calendar.current
        calendar.locale = locale
        return calendar
    }

    static var locale: Locale { shared.locale }
    static var calendar: Calendar { shared.calendar }
}

/// Picks the Slovenian or English text for the current language.
func L(_ slovenian: String, _ english: String) -> String {
    Loc.shared.isSlovenian ? slovenian : english
}
