import Foundation

/// A translation of a PR's review or walkthrough into a language.
public nonisolated struct TranslationID: Hashable, Sendable {
    let pr: PullRequest.ID
    public let language: ContentLanguage

    public init(pr: PullRequest.ID, language: ContentLanguage) {
        self.pr = pr
        self.language = language
    }
}

enum TranslationError: LocalizedError {
    case changedStructure

    var errorDescription: String? {
        String(localized: "Claude’s translation didn’t match the original.", bundle: .module)
    }
}
