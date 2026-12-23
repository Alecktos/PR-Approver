import Foundation

/// The language Claude writes reviews and walkthroughs in, which the user can
/// switch between without changing the language of the rest of the app.
public nonisolated enum ContentLanguage: String, Codable, CaseIterable, CodingKeyRepresentable, Sendable {
    case english, swedish

    /// The demo has a choice of its own, so it neither follows nor changes the user's.
    public static var storageKey: String {
        #if DEBUG
            if DemoData.isOn { return "demoContentLanguage" }
        #endif
        return "contentLanguage"
    }

    /// The choice in the review and walkthrough switches, which starts out as the app's own language.
    public static var chosen: ContentLanguage {
        UserDefaults.standard.string(forKey: storageKey).flatMap(ContentLanguage.init) ?? app
    }

    public static var app: ContentLanguage {
        #if DEBUG
            if DemoData.isOn { return DemoData.language }
        #endif
        return Bundle.main.preferredLocalizations.first == "sv" ? .swedish : .english
    }

    /// The language's own name, as the switch shows it.
    public var name: String {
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
