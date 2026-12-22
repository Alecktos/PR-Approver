import Foundation

/// Claude's review of a pull request at one commit.
public nonisolated struct PRReview: Codable, Sendable {
    public let commit: String
    public let date: Date
    /// The language Claude wrote the review in.
    public let language: ContentLanguage
    public let summary: String
    public var findings: [Finding]
    /// What Claude did and wrote while reviewing. Nil for reviews from before it was saved.
    public var activity: ClaudeActivity?
    private(set) var translations: [ContentLanguage: Wording] = [:]

    init(commit: String, date: Date, language: ContentLanguage, summary: String, findings: [Finding], activity: ClaudeActivity? = nil) {
        self.commit = commit
        self.date = date
        self.language = language
        self.summary = summary
        self.findings = findings
        self.activity = activity
    }

    /// Reviews saved before they could be translated were all written in English.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        commit = try container.decode(String.self, forKey: .commit)
        date = try container.decode(Date.self, forKey: .date)
        language = try container.decodeIfPresent(ContentLanguage.self, forKey: .language) ?? .english
        summary = try container.decode(String.self, forKey: .summary)
        findings = try container.decode([Finding].self, forKey: .findings)
        activity = try? container.decodeIfPresent(ClaudeActivity.self, forKey: .activity)
        translations = try container.decodeIfPresent([ContentLanguage: Wording].self, forKey: .translations) ?? [:]
    }

    /// The text of a review, apart from what stays the same in every language.
    public struct Wording: Codable, Sendable {
        public let summary: String
        let findings: [FindingWording]
    }

    struct FindingWording: Codable, Sendable {
        let title: String
        let details: String
        let fix: String
    }

    public struct Finding: Codable, Hashable, Sendable {
        public let level: Level
        let category: String
        public let title: String
        public let path: String?
        public let line: Int?
        public let details: String
        public let fix: String
        /// The pending GitHub review it was added to.
        public var comment: URL?
        /// The commit on GitHub that fixes it, pushed from the app.
        public var fixCommit: URL?
    }

    public enum Level: String, Codable, CaseIterable, Sendable {
        case blocking, shouldFix, nit

        public var title: LocalizedStringResource {
            switch self {
            case .blocking: LocalizedStringResource("Blocking", bundle: .module)
            case .shouldFix: LocalizedStringResource("Should fix", bundle: .module)
            case .nit: LocalizedStringResource("Nit", bundle: .module)
            }
        }
    }

    public func isOutdated(for pr: PullRequest) -> Bool {
        commit != pr.headCommit
    }

    public func count(_ level: Level) -> Int {
        findings.count { $0.level == level }
    }

    var wording: Wording {
        Wording(summary: summary, findings: findings.map { FindingWording(title: $0.title, details: $0.details, fix: $0.fix) })
    }

    public func hasWording(in language: ContentLanguage) -> Bool {
        language == self.language || translations[language] != nil
    }

    /// The review written in the language, or nil until it's been translated into it.
    public func `in`(_ language: ContentLanguage) -> PRReview? {
        guard language != self.language else { return self }
        guard let translation = translations[language] else { return nil }
        var translated = PRReview(
            commit: commit, date: date, language: language, summary: translation.summary, findings: [], activity: activity)
        translated.findings = zip(findings, translation.findings).map { finding, wording in
            Finding(
                level: finding.level, category: finding.category, title: wording.title, path: finding.path,
                line: finding.line, details: wording.details, fix: wording.fix, comment: finding.comment,
                fixCommit: finding.fixCommit
            )
        }
        return translated
    }

    public mutating func add(_ translation: Wording, in language: ContentLanguage) throws {
        guard translation.findings.count == findings.count else { throw TranslationError.changedStructure }
        translations[language] = translation
    }
}

extension PRReview.Finding {
    /// The comment on GitHub, in the language the finding is written in.
    public func commentBody(in language: ContentLanguage) -> String {
        """
        **\(language.string(level.title)) · \(language.string(categoryTitle)): \(title)**

        \(details)

        **\(language.string(LocalizedStringResource("Fix:", bundle: .module)))** \(fix)
        """
    }

    /// Claude names the category in English, from the review schema's list.
    public var categoryTitle: LocalizedStringResource {
        switch category {
        case "Bug": LocalizedStringResource("Bug", bundle: .module)
        case "Security": LocalizedStringResource("Security", bundle: .module)
        case "Performance": LocalizedStringResource("Performance", bundle: .module)
        case "Design": LocalizedStringResource("Design", bundle: .module)
        case "Tests": LocalizedStringResource("Tests", bundle: .module)
        case "Docs": LocalizedStringResource("Docs", bundle: .module)
        case "Style": LocalizedStringResource("Style", bundle: .module)
        default: LocalizedStringResource(String.LocalizationValue(category), bundle: .module)
        }
    }

    public var location: String? {
        guard let path else { return nil }
        return line.map { "\(path):\($0)" } ?? path
    }

    public func url(in pr: PullRequest) -> URL? {
        path.flatMap { pr.changesURL(path: $0, line: line) }
    }
}
