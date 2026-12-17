import Foundation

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
