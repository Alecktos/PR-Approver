import CryptoKit
import Foundation

enum CheckState {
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

enum ReviewDecision {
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

struct PullRequest: Identifiable, Hashable {
    let id: String
    let repository: String
    let number: Int
    let title: String
    let author: String
    let url: URL
    let createdAt: Date
    let isDraft: Bool
    let headCommit: String
    let checks: CheckState
    let review: ReviewDecision
    let approvedBy: [String]
}

extension PullRequest {
    /// Links to the file, or its line, in the PR's Files Changed view, where
    /// GitHub anchors each file by the SHA-256 of its path.
    func changesURL(path: String, line: Int?) -> URL? {
        let fileAnchor = SHA256.hash(data: Data(path.utf8)).map { String(format: "%02x", $0) }.joined()
        let lineAnchor = line.map { "R\($0)" } ?? ""
        return URL(string: "\(url.absoluteString)/files#diff-\(fileAnchor)\(lineAnchor)")
    }
}
