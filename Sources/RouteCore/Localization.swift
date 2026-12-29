import Foundation

/// Languages the UI and CLI are written in.
public enum AppLanguage: Sendable {
    case korean
    case english

    /// The first supported language in the user's preferred order, else English.
    static func resolve(_ preferred: [String]) -> AppLanguage {
        for identifier in preferred {
            switch Locale.Language(identifier: identifier).languageCode {
            case .korean: return .korean
            case .english: return .english
            default: continue
            }
        }
        return .english
    }

    /// Read once at launch, like the rest of macOS.
    public static let current = resolve(Locale.preferredLanguages)
}

/// Picks the text for the user's language. Both versions sit next to each other in the code because the CLI is
/// a bare executable without a bundle to load `.strings` files from.
public func tr(ko: String, en: String, in language: AppLanguage = .current) -> String {
    switch language {
    case .korean: ko
    case .english: en
    }
}
