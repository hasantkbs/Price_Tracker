import SwiftUI

/// Supporting localizable strings helper for common patterns
extension String {
    /// Placeholder: "%@" için localization
    func localized(with value: String) -> String {
        return String(format: localized(), value)
    }

    /// Numeric: "%lld" için localization
    func localized(with value: Int) -> String {
        return String(format: localized(), value)
    }

    /// Double value: "%.2f" için
    func localized(with value: Double) -> String {
        return String(format: localized(), value)
    }
}

/// View modifier for managing text color based on language
struct LocalizationEnvironment: EnvironmentKey {
    static let defaultValue: Language = .turkish
}

extension EnvironmentValues {
    var currentLanguage: Language {
        get { self[LocalizationEnvironment.self] }
        set { self[LocalizationEnvironment.self] = newValue }
    }
}

/// System language detection (fallback if user doesn't set language)
extension LanguageManager {
    func detectSystemLanguage() -> Language {
        let deviceLanguages = Locale.preferredLanguages.first ?? "en"
        if deviceLanguages.hasPrefix("tr") {
            return .turkish
        }
        return .english
    }

    func setLanguageIfNeeded() {
        // Eğer kullanıcı hiç dil seçmemişse sistem dilini kullan
        if UserDefaults.standard.string(forKey: "selectedLanguage") == nil {
            let detected = detectSystemLanguage()
            selectedLanguage = detected
        }
    }
}
