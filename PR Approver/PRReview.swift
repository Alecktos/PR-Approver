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
        **\(level.title) · \(category): \(title)**

        \(details)

        **Fix:** \(fix)
        """
    }

    var location: String? {
        guard let path else { return nil }
        return line.map { "\(path):\($0)" } ?? path
    }

    func url(in pr: PullRequest) -> URL? {
        path.flatMap { pr.changesURL(path: $0, line: line) }
    }
}
