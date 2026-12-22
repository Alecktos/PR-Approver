import Foundation

/// Claude's story of a pull request's changes at one commit, told as the
/// flows through the code that the PR adds or changes.
public nonisolated struct PRWalkthrough: Codable, Sendable {
    public let commit: String
    public let date: Date
    /// The language Claude wrote the walkthrough in.
    public let language: ContentLanguage
    public let overview: String
    public let flows: [Flow]
    /// What Claude did and wrote while making it. Nil for walkthroughs from before it was saved.
    public var activity: ClaudeActivity?
    private(set) var translations: [ContentLanguage: Wording] = [:]

    init(commit: String, date: Date, language: ContentLanguage, overview: String, flows: [Flow], activity: ClaudeActivity? = nil) {
        self.commit = commit
        self.date = date
        self.language = language
        self.overview = overview
        self.flows = flows
        self.activity = activity
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        commit = try container.decode(String.self, forKey: .commit)
        date = try container.decode(Date.self, forKey: .date)
        language = try container.decode(ContentLanguage.self, forKey: .language)
        overview = try container.decode(String.self, forKey: .overview)
        flows = try container.decode([Flow].self, forKey: .flows)
        activity = try container.decodeIfPresent(ClaudeActivity.self, forKey: .activity)
        translations = try container.decodeIfPresent([ContentLanguage: Wording].self, forKey: .translations) ?? [:]
    }

    /// The text of a walkthrough, apart from the code and what stays the same in every language.
    public struct Wording: Codable, Sendable {
        public let overview: String
        let flows: [FlowWording]
    }

    struct FlowWording: Codable, Sendable {
        let title: String
        let story: String
        let steps: [StepWording]
    }

    struct StepWording: Codable, Sendable {
        let title: String
        let explanation: String
        let watchFor: String?
    }

    /// One path through the code, from what sets it off to what it ends with.
    public struct Flow: Codable, Hashable, Sendable {
        public let title: String
        public let story: String
        /// In the order the code runs them.
        public let steps: [Step]
    }

    public struct Step: Codable, Hashable, Sendable {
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
        Wording(
            overview: overview,
            flows: flows.map { flow in
                FlowWording(
                    title: flow.title, story: flow.story,
                    steps: flow.steps.map { StepWording(title: $0.title, explanation: $0.explanation, watchFor: $0.watchFor) }
                )
            }
        )
    }

    public func hasWording(in language: ContentLanguage) -> Bool {
        language == self.language || translations[language] != nil
    }

    /// The walkthrough written in the language, or nil until it's been translated into it.
    public func `in`(_ language: ContentLanguage) -> PRWalkthrough? {
        guard language != self.language else { return self }
        guard let translation = translations[language] else { return nil }
        let translatedFlows = zip(flows, translation.flows).map { flow, wording in
            Flow(title: wording.title, story: wording.story, steps: zip(flow.steps, wording.steps).map(Self.translate))
        }
        return PRWalkthrough(
            commit: commit, date: date, language: language, overview: translation.overview, flows: translatedFlows, activity: activity
        )
    }

    private static func translate(_ step: Step, to wording: StepWording) -> Step {
        Step(
            title: wording.title, role: step.role, path: step.path, explanation: wording.explanation,
            watchFor: wording.watchFor, lines: step.lines
        )
    }

    public mutating func add(_ translation: Wording, in language: ContentLanguage) throws {
        guard translation.flows.map(\.steps.count) == flows.map(\.steps.count) else { throw TranslationError.changedStructure }
        translations[language] = translation
    }
}
