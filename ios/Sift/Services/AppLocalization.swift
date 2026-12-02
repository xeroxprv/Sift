import Foundation

enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case en = "en"
    case fr = "fr"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .en: return "English"
        case .fr: return "Français"
        }
    }
}

enum L10n {
    static func t(_ en: String, _ fr: String, lang: AppLanguage) -> String {
        lang == .fr ? fr : en
    }
}
