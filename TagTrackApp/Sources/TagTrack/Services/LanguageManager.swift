import SwiftUI

enum Language: String, CaseIterable {
    case turkish = "tr"
    case english = "en"
    
    var name: String {
        switch self {
        case .turkish: return "Türkçe"
        case .english: return "English"
        }
    }
}

class LanguageManager: ObservableObject {
    static let shared = LanguageManager()

    private static let storageKey = "selectedLanguage"

    // @AppStorage burada kasıtlı olarak kullanılmıyor: bu sınıf bir View değil,
    // @AppStorage'ın SwiftUI güncelleme döngüsüne bağlı otomatik "objectWillChange" tetiklemesi
    // sadece View struct'ları içinde çalışır — burada kullanılırsa dil değişince UserDefaults'a
    // yazılır ama hâlihazırda ekranda olan (yeniden oluşturulmayan) View'lar bundan haberdar olmaz.
    @Published var selectedLanguage: Language {
        didSet {
            UserDefaults.standard.set(selectedLanguage.rawValue, forKey: Self.storageKey)
        }
    }

    private init() {
        if let raw = UserDefaults.standard.string(forKey: Self.storageKey),
           let saved = Language(rawValue: raw) {
            selectedLanguage = saved
        } else {
            selectedLanguage = .turkish
        }
    }

    var bundle: Bundle {
        if let path = Bundle.main.path(forResource: selectedLanguage.rawValue, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }
        return Bundle.main
    }
}

extension String {
    func localized() -> String {
        return NSLocalizedString(self, bundle: LanguageManager.shared.bundle, comment: "")
    }
    
    func localized(with arguments: [CVarArg]) -> String {
        return String(format: localized(), arguments: arguments)
    }
}

struct LocalizedText: View {
    let key: String
    let arguments: [CVarArg]
    
    init(_ key: String, arguments: [CVarArg] = []) {
        self.key = key
        self.arguments = arguments
    }
    
    var body: some View {
        Text(arguments.isEmpty ? key.localized() : key.localized(with: arguments))
    }
}
