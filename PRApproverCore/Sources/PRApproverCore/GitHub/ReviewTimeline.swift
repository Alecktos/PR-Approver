import Foundation

/// The latest reviews, comments and review requests of a pull request, oldest first.
nonisolated struct ReviewTimeline: Decodable {
    let nodes: [Item]

    /// Commits aren't among the items: GitHub places them by the date they were
    /// made, which can be before a review of the code they were pushed on top of.
    static let selection = """
        timelineItems(last: 50, itemTypes: [PULL_REQUEST_REVIEW, ISSUE_COMMENT, REVIEW_REQUESTED_EVENT, READY_FOR_REVIEW_EVENT]) {
          nodes {
            ... on PullRequestReview { state viewerDidAuthor commit { oid } author { __typename login } }
            ... on IssueComment { author { __typename login } }
            ... on ReviewRequestedEvent { author: actor { __typename login } }
            ... on ReadyForReviewEvent { author: actor { __typename login } }
          }
        }
        """

    struct Item: Decodable {
        let state: String?
        let viewerDidAuthor: Bool?
        let commit: Commit?
        let author: Author?

        /// Whether it's a review that sets what the user thinks of the PR, which a comment doesn't.
        fileprivate var isViewersVerdict: Bool {
            viewerDidAuthor == true && ["APPROVED", "CHANGES_REQUESTED", "DISMISSED"].contains(state)
        }
    }

    struct Commit: Decodable {
        let oid: String
    }

    struct Author: Decodable {
        let typename: String
        let login: String

        enum CodingKeys: String, CodingKey {
            case typename = "__typename"
            case login
        }
    }

    /// Whether the user has requested changes and nobody has done anything
    /// since: no new commits, and no comment, review or review request from
    /// anyone but the user and bots.
    func awaitsRequestedChanges(onHead headCommit: String) -> Bool {
        guard let index = nodes.lastIndex(where: \.isViewersVerdict) else { return false }
        let verdict = nodes[index]
        guard verdict.state == "CHANGES_REQUESTED", verdict.commit?.oid == headCommit else { return false }
        return nodes[(index + 1)...].allSatisfy { $0.author?.typename == "Bot" || $0.author?.login == verdict.author?.login }
    }
}
