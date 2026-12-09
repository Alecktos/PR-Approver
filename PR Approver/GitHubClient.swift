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

enum ApprovalError: LocalizedError {
    case failingChecks

    var errorDescription: String? {
        switch self {
        case .failingChecks: "CI is failing, so the PR can’t be approved."
        }
    }
}

enum GitHubAPIError: LocalizedError {
    case unauthorized
    case http(status: Int)
    case graphQL(messages: [String])

    var errorDescription: String? {
        switch self {
        case .unauthorized:
            "GitHub rejected the token (401). Run `gh auth refresh` and try again."
        case .http(let status):
            "GitHub responded with HTTP \(status)."
        case .graphQL(let messages):
            messages.joined(separator: "\n")
        }
    }
}

struct GitHubClient {
    let token: String

    private static let endpoint = URL(string: "https://api.github.com/graphql")!

    private static let openPRs = "is:pr is:open archived:false"
    private static let openHumanPRs = "\(openPRs) -author:app/dependabot"
    private static let openDependabotPRs = "\(openPRs) author:app/dependabot"

    private static let pullRequestNodesFragment = """
        fragment PullRequestNodes on SearchResultItemConnection {
          nodes {
            ... on PullRequest {
              id
              number
              title
              url
              createdAt
              isDraft
              headRefOid
              reviewDecision
              author { login }
              repository { nameWithOwner }
              commits(last: 1) { nodes { commit { statusCheckRollup { state } } } }
              latestOpinionatedReviews(first: 20, writersOnly: true) { nodes { state author { login } } }
            }
          }
        }
        """

    private static let searchQuery = """
        query($q: String!) {
          search(type: ISSUE, first: 100, query: $q) { ...PullRequestNodes }
        }
        """ + pullRequestNodesFragment

    private static let involvedQuery = """
        query($reviewRequested: String!, $authored: String!, $participating: String!) {
          reviewRequested: search(type: ISSUE, first: 100, query: $reviewRequested) { ...PullRequestNodes }
          authored: search(type: ISSUE, first: 100, query: $authored) { ...PullRequestNodes }
          participating: search(type: ISSUE, first: 100, query: $participating) { ...PullRequestNodes }
        }
        """ + pullRequestNodesFragment

    private static let reviewedByMeQuery = """
        query($q: String!) {
          viewer { login }
          search(type: ISSUE, first: 100, query: $q) { ...PullRequestNodes }
        }
        """ + pullRequestNodesFragment

    private static let headQuery = """
        query($id: ID!) {
          node(id: $id) {
            ... on PullRequest {
              headRefOid
              commits(last: 1) { nodes { commit { statusCheckRollup { state } } } }
            }
          }
        }
        """

    private static let approveMutation = """
        mutation($id: ID!, $commit: GitObjectID!) {
          addPullRequestReview(input: { pullRequestId: $id, commitOID: $commit, event: APPROVE }) {
            pullRequestReview { state }
          }
        }
        """

    private static let lineCommentMutation = """
        mutation($id: ID!, $commit: GitObjectID!, $path: String!, $line: Int!, $body: String!) {
          addPullRequestReview(input: {
            pullRequestId: $id, commitOID: $commit, event: COMMENT,
            threads: [{ path: $path, line: $line, side: RIGHT, body: $body }]
          }) {
            pullRequestReview { url }
          }
        }
        """

    private static let commentMutation = """
        mutation($id: ID!, $body: String!) {
          addComment(input: { subjectId: $id, body: $body }) {
            commentEdge { node { url } }
          }
        }
        """

    func fetchDependabotReviewRequested() async throws -> [PullRequest] {
        let data: SearchData = try await send(
            Self.searchQuery,
            variables: ["q": "\(Self.openDependabotPRs) review-requested:@me"]
        )
        return data.search.pullRequests
    }

    func fetchInvolved() async throws -> [Involvement: [PullRequest]] {
        let data: InvolvedData = try await send(Self.involvedQuery, variables: [
            "reviewRequested": "\(Self.openHumanPRs) review-requested:@me",
            "authored": "\(Self.openHumanPRs) author:@me",
            "participating": "\(Self.openHumanPRs) involves:@me -author:@me",
        ])
        return [
            .reviewRequested: data.reviewRequested.pullRequests,
            .authored: data.authored.pullRequests,
            .participating: data.participating.pullRequests,
        ]
    }

    func fetchApprovedByMe() async throws -> [PullRequest] {
        try await fetchApprovedByMe(among: Self.openHumanPRs)
    }

    func fetchDependabotApprovedByMe() async throws -> [PullRequest] {
        try await fetchApprovedByMe(among: Self.openDependabotPRs)
    }

    private func fetchApprovedByMe(among openPRs: String) async throws -> [PullRequest] {
        let data: ReviewedByMeData = try await send(
            Self.reviewedByMeQuery,
            variables: ["q": "\(openPRs) reviewed-by:@me"]
        )
        return data.search.pullRequests.filter { $0.approvedBy.contains(data.viewer.login) }
    }

    /// Approves the PR's current head, after checking that its CI isn't failing:
    /// the checks shown in the list may be older than the last push.
    func approve(_ pr: PullRequest) async throws {
        let head: HeadData = try await send(Self.headQuery, variables: ["id": pr.id])
        guard head.node.checks != .failure else { throw ApprovalError.failingChecks }
        let _: ApproveData = try await send(Self.approveMutation, variables: ["id": pr.id, "commit": head.node.headRefOid])
    }

    /// Comments on the line of the commit it was written for, or on the PR as a
    /// whole when it names no line, and returns the comment's URL.
    func comment(_ body: String, on pr: PullRequest, path: String?, line: Int?, commit: String) async throws -> URL {
        guard let path, let line else {
            let data: CommentData = try await send(Self.commentMutation, variables: ["id": pr.id, "body": body])
            return data.addComment.commentEdge.node.url
        }
        let variables = LineCommentVariables(id: pr.id, commit: commit, path: path, line: line, body: body)
        let data: LineCommentData = try await send(Self.lineCommentMutation, variables: variables)
        return data.addPullRequestReview.pullRequestReview.url
    }

    private func send<Response: Decodable>(_ query: String, variables: some Encodable) async throws -> Response {
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(GraphQLRequest(query: query, variables: variables))

        let (body, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw GitHubAPIError.unauthorized }
        guard (200..<300).contains(status) else { throw GitHubAPIError.http(status: status) }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(GraphQLResponse<Response>.self, from: body)
        if let errors = decoded.errors, !errors.isEmpty {
            throw GitHubAPIError.graphQL(messages: errors.map(\.message))
        }
        guard let data = decoded.data else { throw GitHubAPIError.graphQL(messages: ["GitHub sent an empty response."]) }
        return data
    }
}

private struct GraphQLRequest<Variables: Encodable>: Encodable {
    let query: String
    let variables: Variables
}

private struct GraphQLResponse<T: Decodable>: Decodable {
    let data: T?
    let errors: [Message]?

    struct Message: Decodable {
        let message: String
    }
}

private struct ApproveData: Decodable {}

private struct HeadData: Decodable {
    let node: Node

    struct Node: Decodable {
        let headRefOid: String
        let commits: PullRequestNode.Commits

        var checks: CheckState {
            CheckState(rollupState: commits.nodes.last?.commit.statusCheckRollup?.state)
        }
    }
}

private struct LineCommentVariables: Encodable {
    let id: String
    let commit: String
    let path: String
    let line: Int
    let body: String
}

private struct LineCommentData: Decodable {
    let addPullRequestReview: AddPullRequestReview

    struct AddPullRequestReview: Decodable {
        let pullRequestReview: Review
    }

    struct Review: Decodable {
        let url: URL
    }
}

private struct CommentData: Decodable {
    let addComment: AddComment

    struct AddComment: Decodable {
        let commentEdge: CommentEdge
    }

    struct CommentEdge: Decodable {
        let node: Comment
    }

    struct Comment: Decodable {
        let url: URL
    }
}

private struct SearchData: Decodable {
    let search: PullRequestConnection
}

private struct ReviewedByMeData: Decodable {
    let viewer: Viewer
    let search: PullRequestConnection

    struct Viewer: Decodable {
        let login: String
    }
}

private struct InvolvedData: Decodable {
    let reviewRequested: PullRequestConnection
    let authored: PullRequestConnection
    let participating: PullRequestConnection
}

private struct PullRequestConnection: Decodable {
    let nodes: [PullRequestNode?]

    var pullRequests: [PullRequest] {
        nodes.compactMap { $0?.pullRequest }
    }
}

private struct PullRequestNode: Decodable {
    let id: String
    let number: Int
    let title: String
    let url: URL
    let createdAt: Date
    let isDraft: Bool
    let headRefOid: String
    let reviewDecision: String?
    let author: Author?
    let repository: Repository
    let commits: Commits
    let latestOpinionatedReviews: Reviews

    struct Author: Decodable {
        let login: String
    }

    struct Repository: Decodable {
        let nameWithOwner: String
    }

    struct Commits: Decodable {
        let nodes: [CommitNode]
    }

    struct CommitNode: Decodable {
        let commit: Commit
    }

    struct Commit: Decodable {
        let statusCheckRollup: StatusCheckRollup?
    }

    struct StatusCheckRollup: Decodable {
        let state: String
    }

    struct Reviews: Decodable {
        let nodes: [Review]
    }

    struct Review: Decodable {
        let state: String
        let author: Author?
    }

    private var approvers: [String] {
        latestOpinionatedReviews.nodes
            .filter { $0.state == "APPROVED" }
            .map { $0.author?.login ?? Self.deletedAuthor }
    }

    // GitHub returns a null author when the account has been deleted, and shows it as "ghost".
    private static let deletedAuthor = "ghost"

    var pullRequest: PullRequest {
        PullRequest(
            id: id,
            repository: repository.nameWithOwner,
            number: number,
            title: title,
            author: author?.login ?? Self.deletedAuthor,
            url: url,
            createdAt: createdAt,
            isDraft: isDraft,
            headCommit: headRefOid,
            checks: CheckState(rollupState: commits.nodes.last?.commit.statusCheckRollup?.state),
            review: ReviewDecision(rawDecision: reviewDecision),
            approvedBy: approvers
        )
    }
}
