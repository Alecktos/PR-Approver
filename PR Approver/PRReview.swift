import Foundation

/// Claude's review of a pull request at one commit.
struct PRReview: Codable {
    let commit: String
    let date: Date
    let summary: String
    var findings: [Finding]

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

        var title: String {
            switch self {
            case .blocking: String(localized: "Blocking")
            case .shouldFix: String(localized: "Should fix")
            case .nit: String(localized: "Nit")
            }
        }

        /// The title in comments on GitHub, which stay in English for everyone reading the PR.
        var commentTitle: String {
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
}

extension PRReview.Finding {
    var commentBody: String {
        """
        **\(level.commentTitle) · \(category): \(title)**

        \(details)

        **Fix:** \(fix)
        """
    }

    /// The category in the user's language. Claude names it in English, from the review schema's list.
    var localizedCategory: String {
        switch category {
        case "Bug": String(localized: "Bug")
        case "Security": String(localized: "Security")
        case "Performance": String(localized: "Performance")
        case "Design": String(localized: "Design")
        case "Tests": String(localized: "Tests")
        case "Docs": String(localized: "Docs")
        case "Style": String(localized: "Style")
        default: category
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
