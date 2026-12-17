import Foundation

/// Claude's guided route through a pull request's changes at one commit.
public nonisolated struct PRWalkthrough: Codable, Sendable {
    public let commit: String
    public let date: Date
    /// The language Claude wrote the walkthrough in.
    public let language: ContentLanguage
    public let overview: String
    public let stops: [Stop]
    private(set) var translations: [ContentLanguage: Wording] = [:]

    init(commit: String, date: Date, language: ContentLanguage, overview: String, stops: [Stop]) {
        self.commit = commit
        self.date = date
        self.language = language
        self.overview = overview
        self.stops = stops
    }

    /// Walkthroughs saved before they could be translated were written in the app's language.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        commit = try container.decode(String.self, forKey: .commit)
        date = try container.decode(Date.self, forKey: .date)
        language = try container.decodeIfPresent(ContentLanguage.self, forKey: .language) ?? .app
        overview = try container.decode(String.self, forKey: .overview)
        stops = try container.decode([Stop].self, forKey: .stops)
        translations = try container.decodeIfPresent([ContentLanguage: Wording].self, forKey: .translations) ?? [:]
    }

    /// The text of a walkthrough, apart from the code and what stays the same in every language.
    public struct Wording: Codable, Sendable {
        public let overview: String
        let stops: [StopWording]
    }

    struct StopWording: Codable, Sendable {
        let title: String
        let explanation: String
        let watchFor: String?
    }

    public struct Stop: Codable, Hashable, Sendable {
        public let title: String
        public let role: Role
        public let path: String
        public let explanation: String
        public let watchFor: String?
        public let lines: [Line]

        public var firstLineNumber: Int? {
            lines.lazy.compactMap(\.number).first
        }
    }

    public enum Role: String, Codable, Sendable {
        case entryPoint, coreLogic, data, userInterface, integration, tests, configuration
    }

    public struct Line: Codable, Hashable, Sendable {
        public let kind: Kind
        public let number: Int?
        public let text: String
    }

    public enum Kind: String, Codable, Sendable {
        case added, removed, context
    }

    public func isOutdated(for pr: PullRequest) -> Bool {
        commit != pr.headCommit
    }

    var wording: Wording {
        Wording(overview: overview, stops: stops.map { StopWording(title: $0.title, explanation: $0.explanation, watchFor: $0.watchFor) })
    }

    public func hasWording(in language: ContentLanguage) -> Bool {
        language == self.language || translations[language] != nil
    }

    /// The walkthrough written in the language, or nil until it's been translated into it.
    public func `in`(_ language: ContentLanguage) -> PRWalkthrough? {
        guard language != self.language else { return self }
        guard let translation = translations[language] else { return nil }
        let translatedStops = zip(stops, translation.stops).map { stop, wording in
            Stop(
                title: wording.title, role: stop.role, path: stop.path, explanation: wording.explanation,
                watchFor: wording.watchFor, lines: stop.lines
            )
        }
        return PRWalkthrough(commit: commit, date: date, language: language, overview: translation.overview, stops: translatedStops)
    }

    public mutating func add(_ translation: Wording, in language: ContentLanguage) throws {
        guard translation.stops.count == stops.count else { throw TranslationError.changedStructure }
        translations[language] = translation
    }
}
