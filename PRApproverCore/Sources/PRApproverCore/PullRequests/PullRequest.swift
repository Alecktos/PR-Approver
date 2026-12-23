import CryptoKit
import Foundation

public nonisolated enum CheckState: Sendable {
    case success, pending, failure, none

    init(rollupState: String?) {
        switch rollupState {
        case "SUCCESS": self = .success
        case "PENDING", "EXPECTED": self = .pending
        case "FAILURE", "ERROR": self = .failure
        default: self = .none
        }
    }
}

public nonisolated enum ReviewDecision: Sendable {
    case approved, changesRequested, reviewRequired, none

    init(rawDecision: String?) {
        switch rawDecision {
        case "APPROVED": self = .approved
        case "CHANGES_REQUESTED": self = .changesRequested
        case "REVIEW_REQUIRED": self = .reviewRequired
        default: self = .none
        }
    }
}

public nonisolated struct PullRequest: Identifiable, Hashable, Sendable {
    public let id: String
    public let repository: String
    public let number: Int
    public let title: String
    public let author: String
    public let url: URL
    public let createdAt: Date
    public let isDraft: Bool
    public let headCommit: String
    public let baseBranch: String
    public let headBranch: String
    /// The repository the PR's branch is in, such as a fork, or nil when it's been deleted.
    public let headRepository: String?
    public let checks: CheckState
    public let review: ReviewDecision
    public let approvedBy: [String]
    /// Whether the user has requested changes and nobody has answered with a commit, comment or review request.
    public let awaitsRequestedChanges: Bool
}

extension PullRequest {
    /// Links to the file, or its line, in the PR's Files Changed view, where
    /// GitHub anchors each file by the SHA-256 of its path.
    public func changesURL(path: String, line: Int?) -> URL? {
        let fileAnchor = SHA256.hash(data: Data(path.utf8)).map { String(format: "%02x", $0) }.joined()
        let lineAnchor = line.map { "R\($0)" } ?? ""
        return URL(string: "\(url.absoluteString)/files#diff-\(fileAnchor)\(lineAnchor)")
    }
}
