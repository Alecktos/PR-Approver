import Foundation

enum FixError: LocalizedError {
    case branchDeleted
    case newCommits

    var errorDescription: String? {
        switch self {
        case .branchDeleted:
            String(localized: "The PR’s branch is in a repository that has been deleted, so nothing can be pushed to it.", bundle: .module)
        case .newCommits:
            String(localized: "The PR has new commits since the fix was made. Make the fix again to base it on them.", bundle: .module)
        }
    }
}

/// A checkout of a pull request's newest commit to change, commit and push
/// from. It stays until it's closed, so the user can look at the change first.
public nonisolated struct FixWorkspace: Sendable {
    let pr: PullRequest
    let checkout: PRCheckout
    private let repository: LocalRepository
    private let git: Git

    private static let longestPush = Duration.seconds(2 * 60)

    /// Uses the user's own clone when there is one, or else a temporary clone from GitHub.
    @MainActor
    public static func open(for pr: PullRequest) async throws -> FixWorkspace {
        guard pr.headRepository != nil else { throw FixError.branchDeleted }
        await PRCheckout.removeLeftovers()
        if let repository = await LocalRepository.find(for: pr, in: RepositoryFolders.chosen),
            let checkout = await PRCheckout.make(of: pr, from: repository)
        {
            return await FixWorkspace(pr: pr, checkout: checkout, repository: repository)
        }
        let folder = PRCheckout.newFolder()
        do {
            let repository = try await LocalRepository.clone(for: pr, into: folder)
            let checkout = try await PRCheckout.make(of: pr, from: repository, in: folder)
            return await FixWorkspace(pr: pr, checkout: checkout, repository: repository)
        } catch {
            await PRCheckout.remove(folder)
            throw error
        }
    }

    init(pr: PullRequest, checkout: PRCheckout, repository: LocalRepository) async {
        self.pr = pr
        self.checkout = checkout
        self.repository = repository
        git = await Git(folder: checkout.code, options: ["--literal-pathspecs"]).withoutFilters()
    }

    func recentCommits() async throws -> String {
        try await git.run(["log", "--max-count=10", "--format=%s", checkout.commit])
    }

    /// Stages every change in the checkout and returns them. What's staged is
    /// what `push` commits, so the user pushes exactly what they've seen.
    @concurrent
    func stageChanges() async throws -> [ChangedFile] {
        try await git.run(["add", "--all"])
        let diff = ["diff", "--cached", "--no-ext-diff", "--no-textconv", "--no-color", "--no-renames"]
        let entries = try await git.run(diff + ["--name-status", "-z"]).split(separator: "\0")
        var files: [ChangedFile] = []
        for index in stride(from: 0, to: entries.count - 1, by: 2) {
            let path = String(entries[index + 1])
            let patch = try await git.run(diff + ["--", path])
            files.append(ChangedFile(path: path, gitStatus: entries[index], diff: patch))
        }
        return files
    }

    /// Commits the staged changes as the user and pushes them to the PR's
    /// branch, unless it has moved on. Returns the commit's page on GitHub.
    @concurrent
    public func push(message: String) async throws -> URL {
        guard let headRepository = pr.headRepository else { throw FixError.branchDeleted }
        // A push that failed has already made its commit.
        try await git.run(["reset", "--quiet", "--soft", checkout.commit])
        try await git.run(["commit", "--quiet", "--message", message])
        let commit = try await git.run(["rev-parse", "HEAD"])
        let isInPRsRepository = headRepository.lowercased() == pr.repository.lowercased()
        let destination = isInPRsRepository ? repository.url : try pr.cloneURL(of: headRepository)
        do {
            try await git.run(
                ["push", "--quiet", "--no-follow-tags", "--recurse-submodules=no", destination, "\(commit):refs/heads/\(pr.headBranch)"],
                timeLimit: Self.longestPush
            )
        } catch GitError.failed(let details) where details.contains("fetch first") || details.contains("non-fast-forward") {
            throw FixError.newCommits
        }
        return pr.url.appending(path: "commits/\(commit)")
    }

    public func close() async {
        await PRCheckout.remove(checkout.folder)
    }
}

nonisolated extension ChangedFile {
    /// A file from git's own diff, with its status letter from `--name-status`.
    init(path: String, gitStatus: Substring, diff: String) {
        let lines = diff.firstRange(of: "\n@@ ").map { DiffLine.lines(ofPatch: String(diff[$0.lowerBound...])) }
        let status: Status =
            switch gitStatus {
            case "A": .added
            case "D": .removed
            case "M": .modified
            default: .other
            }
        self.init(
            path: path, previousPath: nil, status: status, additions: lines?.count { $0.kind == .added } ?? 0,
            deletions: lines?.count { $0.kind == .removed } ?? 0, lines: lines
        )
    }
}
