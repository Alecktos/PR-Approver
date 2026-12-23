import Foundation

@testable import PRApproverCore

extension PullRequest {
    static func example(headCommit: String = "abc123", headRepository: String? = "example/app") -> PullRequest {
        PullRequest(
            id: "PR_1", repository: "example/app", number: 7, title: "Add a thing", author: "someone",
            url: URL(string: "https://github.com/example/app/pull/7")!, createdAt: .distantPast, isDraft: false,
            headCommit: headCommit, baseBranch: "main", headBranch: "feature",
            headRepository: headRepository, checks: .success, review: .none, approvedBy: [],
            awaitsRequestedChanges: false
        )
    }
}

extension ChangedFile {
    static func modified(_ path: String) -> ChangedFile {
        ChangedFile(path: path, previousPath: nil, status: .modified, additions: 1, deletions: 0, lines: nil)
    }
}

func decode<T: Decodable>(_ type: T.Type, from json: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
}

func roundTrip<T: Codable>(_ value: T) throws -> T {
    try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value))
}
