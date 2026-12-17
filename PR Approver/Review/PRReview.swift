import Foundation

/// Claude's review of a pull request at one commit.
struct PRReview: Codable {
    let commit: String
    let date: Date
    /// The language Claude wrote the review in.
    let language: ContentLanguage
    let summary: String
    var findings: [Finding]
    private(set) var translations: [ContentLanguage: Wording] = [:]

    init(commit: String, date: Date, language: ContentLanguage, summary: String, findings: [Finding]) {
        self.commit = commit
        self.date = date
        self.language = language
        self.summary = summary
        self.findings = findings
    }

    /// Reviews saved before they could be translated were all written in English.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        commit = try container.decode(String.self, forKey: .commit)
        date = try container.decode(Date.self, forKey: .date)
        language = try container.decodeIfPresent(ContentLanguage.self, forKey: .language) ?? .english
        summary = try container.decode(String.self, forKey: .summary)
        findings = try container.decode([Finding].self, forKey: .findings)
        translations = try container.decodeIfPresent([ContentLanguage: Wording].self, forKey: .translations) ?? [:]
    }

    /// The text of a review, apart from what stays the same in every language.
    struct Wording: Codable {
        let summary: String
        let findings: [FindingWording]
    }

    struct FindingWording: Codable {
        let title: String
        let details: String
        let fix: String
    }

    struct Finding: Codable, Hashable {
        let level: Level
        let category: String
        let title: String
        let path: String?
        let line: Int?
        let details: String
        let fix: String
        /// The pending GitHub review it was added to.
        var comment: URL?
    }

    enum Level: String, Codable, CaseIterable {
        case blocking, shouldFix, nit

        var title: LocalizedStringResource {
            switch self {
            case .blocking: "Blocking"
            case .shouldFix: "Should fix"
            case .nit: "Nit"
            }
        }
    }

    func isOutdated(for pr: PullRequest) -> Bool {
        commit != pr.headCommit
    }

    func count(_ level: Level) -> Int {
        findings.count { $0.level == level }
    }

    var wording: Wording {
        Wording(summary: summary, findings: findings.map { FindingWording(title: $0.title, details: $0.details, fix: $0.fix) })
    }

    func hasWording(in language: ContentLanguage) -> Bool {
        language == self.language || translations[language] != nil
    }

    /// The review written in the language, or nil until it's been translated into it.
    func `in`(_ language: ContentLanguage) -> PRReview? {
        guard language != self.language else { return self }
        guard let translation = translations[language] else { return nil }
        var translated = PRReview(commit: commit, date: date, language: language, summary: translation.summary, findings: [])
        translated.findings = zip(findings, translation.findings).map { finding, wording in
            Finding(
                level: finding.level, category: finding.category, title: wording.title, path: finding.path,
                line: finding.line, details: wording.details, fix: wording.fix, comment: finding.comment
            )
        }
        return translated
    }

    mutating func add(_ translation: Wording, in language: ContentLanguage) throws {
        guard translation.findings.count == findings.count else { throw TranslationError.changedStructure }
        translations[language] = translation
    }
}

extension PRReview.Finding {
    /// The comment on GitHub, in the language the finding is written in.
    func commentBody(in language: ContentLanguage) -> String {
        """
        **\(language.string(level.title)) · \(language.string(categoryTitle)): \(title)**

        \(details)

        **\(language.string("Fix:"))** \(fix)
        """
    }

    /// Claude names the category in English, from the review schema's list.
    var categoryTitle: LocalizedStringResource {
        switch category {
        case "Bug": "Bug"
        case "Security": "Security"
        case "Performance": "Performance"
        case "Design": "Design"
        case "Tests": "Tests"
        case "Docs": "Docs"
        case "Style": "Style"
        default: LocalizedStringResource(String.LocalizationValue(category))
        }
    }

    var location: String? {
        guard let path else { return nil }
        return line.map { "\(path):\($0)" } ?? path
    }

    func url(in pr: PullRequest) -> URL? {
        path.flatMap { pr.changesURL(path: $0, line: line) }
    }
}
