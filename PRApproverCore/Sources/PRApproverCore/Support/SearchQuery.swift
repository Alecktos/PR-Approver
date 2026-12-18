import Foundation

/// What the developer looks for with Find, matched regardless of case and
/// accents, as Find does elsewhere on the Mac.
public nonisolated struct SearchQuery: Hashable, Sendable {
    public let text: String

    public static let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]

    public init(_ text: String) {
        self.text = text
    }

    public var isEmpty: Bool { text.isEmpty }

    public func matches(_ string: String) -> Bool {
        !isEmpty && string.range(of: text, options: Self.options) != nil
    }
}

nonisolated extension PullRequest {
    public func matches(_ query: SearchQuery) -> Bool {
        [title, repository, author].contains(where: query.matches)
    }
}
