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
        didSet {
            UserDefaults.standard.set(preference.rawValue, forKey: Self.key)
            refresh()
        }
    }

    /// Whether the app is currently showing Slovenian.
    private(set) var isSlovenian = false
    /// Locale for dates and numbers: the chosen language, keeping the device's region.
    private(set) var locale = Locale.current
    private(set) var calendar = Calendar.current

    private init() {
        preference = AppLanguage(rawValue: UserDefaults.standard.string(forKey: Self.key) ?? "") ?? .system
        refresh()
    }

    /// Built once per language change, not on every call: L(), dates and the calendar are read
    /// thousands of times per frame while scrolling.
    private func refresh() {
        let slovenian = switch preference {
        case .sl: true
        case .en: false
        case .system: Locale.preferredLanguages.first?.hasPrefix("sl") ?? false
        }
        let language = slovenian ? "sl" : "en"
        let newLocale = Locale.current.region.map { Locale(identifier: "\(language)_\($0.identifier)") }
            ?? Locale(identifier: language)
        var newCalendar = Calendar.current
        newCalendar.locale = newLocale
        isSlovenian = slovenian
        locale = newLocale
        calendar = newCalendar
    }

    static var locale: Locale { shared.locale }
    static var calendar: Calendar { shared.calendar }
}

/// Picks the Slovenian or English text for the current language.
func L(_ slovenian: String, _ english: String) -> String {
    Loc.shared.isSlovenian ? slovenian : english
}
