import Foundation

enum Language: String, CaseIterable, Identifiable {
    case nl, en
    var id: String { rawValue }
    var label: String { self == .nl ? "Nederlands" : "English" }
}

/// Current interface language. Dutch is the default.
var currentLanguage: Language = Language(rawValue: UserDefaults.standard.string(forKey: "language") ?? "nl") ?? .nl

/// Pick the English or Dutch text.
func T(_ en: String, _ nl: String) -> String {
    currentLanguage == .nl ? nl : en
}
