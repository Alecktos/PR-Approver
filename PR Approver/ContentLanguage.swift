import Foundation

/// The language Claude writes reviews and walkthroughs in, which the user can
/// switch between without changing the language of the rest of the app.
enum ContentLanguage: String, Codable, CaseIterable, CodingKeyRepresentable {
    case english, swedish

    static let storageKey = "contentLanguage"

    /// The choice in the review and walkthrough switches, which starts out as the app's own language.
    static var chosen: ContentLanguage {
        UserDefaults.standard.string(forKey: storageKey).flatMap(ContentLanguage.init) ?? app
    }

    static var app: ContentLanguage {
        Bundle.main.preferredLocalizations.first == "sv" ? .swedish : .english
    }

    /// The language's own name, as the switch shows it.
    var name: String {
        switch self {
        case .english: "English"
        case .swedish: "Svenska"
        }
    }

    /// The language's name in English, for prompts.
    var promptName: String {
        switch self {
        case .english: "English"
        case .swedish: "Swedish"
        }
    }

    func string(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = Locale(identifier: self == .swedish ? "sv" : "en")
        return String(localized: resource)
    }
}

/// A translation of a PR's review or walkthrough into a language.
struct TranslationID: Hashable {
    let pr: PullRequest.ID
    let language: ContentLanguage
}

enum TranslationError: LocalizedError {
    case changedStructure

    var errorDescription: String? {
        String(localized: "Claude’s translation didn’t match the original.")
    }
}
