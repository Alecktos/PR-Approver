import Foundation

public enum PRWorktreeError: LocalizedError {
    case noClone(repository: String)

    public var errorDescription: String? {
        switch self {
        case .noClone(let repository):
            String(
                localized: "There’s no clone of \(repository) in your repository folders. Clone it, or add its folder in Settings.",
                bundle: .module)
        }
    }
}

/// A pull request's code checked out from the user's own clone in a worktree
/// that the user works in, so it's kept until the PR is closed and never
/// changed or removed when it holds work of theirs.
public nonisolated struct PRWorktree: Sendable {
    public let folder: URL
    public let pr: PullRequest.ID
    let repository: LocalRepository
    /// The commit the app checked out. Another one in the worktree is the user's doing.
    private(set) var commit: String
    private(set) var lastOpened: Date

    /// How long a worktree is left alone after it was last opened, while IntelliJ may still have it open.
    static let keptWhileIntelliJRuns = TimeInterval(7 * 24 * 60 * 60)

    /// In the home folder because the caches can be emptied by macOS, and
    /// build tools often can't handle the space in Application Support.
    public static let defaultRoot = URL.homeDirectory.appending(path: ".pr-approver/worktrees", directoryHint: .isDirectory)

    /// Checks out the PR's newest commit in a new worktree of the user's clone.
    @concurrent
    public static func make(
        for pr: PullRequest, clonesIn folders: [URL], root: URL = defaultRoot
    ) async throws -> PRWorktree {
        guard let repository = await LocalRepository.find(for: pr, in: folders) else {
            throw PRWorktreeError.noClone(repository: pr.repository)
        }
        // Git doesn't recognise a worktree that has been deleted by a path that ends in a slash.
        let folder = folder(for: pr, in: root)
        try FileManager.default.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        let head = try await fetchHead(of: pr, into: repository)
        // Git needs --force when it remembers a worktree here that the user has deleted.
        try await Git(folder: repository.folder).withoutFilters().run([
            "worktree", "add", "--quiet", "--force", "--detach", folder.path(percentEncoded: false), head,
        ])
        let worktree = PRWorktree(folder: folder, pr: pr.id, repository: repository, commit: head, lastOpened: .now)
        try worktree.mark()
        return worktree
    }

    /// The worktree that was made for the PR earlier, if it's still there.
    public static func existing(for pr: PullRequest, root: URL = defaultRoot) -> PRWorktree? {
        PRWorktree(markedIn: folder(for: pr, in: root)).flatMap { $0.pr == pr.id ? $0 : nil }
    }

    /// Every worktree in the root that has the app's mark.
    public static func all(in root: URL = defaultRoot) -> [PRWorktree] {
        let files = FileManager.default
        let owners = (try? files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return
            owners
            .flatMap { (try? files.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? [] }
            .compactMap { PRWorktree(markedIn: URL(filePath: $0.path(percentEncoded: false), directoryHint: .notDirectory)) }
    }

    private static func folder(for pr: PullRequest, in root: URL) -> URL {
        root.appending(path: "\(pr.repository)-\(pr.number)", directoryHint: .notDirectory)
    }

    init(folder: URL, pr: PullRequest.ID, repository: LocalRepository, commit: String, lastOpened: Date) {
        self.folder = folder
        self.pr = pr
        self.repository = repository
        self.commit = commit
        self.lastOpened = lastOpened
    }

    /// Nil when there's no worktree in the folder, or it isn't one the app has made for IntelliJ.
    public init?(markedIn folder: URL) {
        guard let metadata = Self.gitMetadata(of: folder), let mark = WorktreeMark(in: metadata),
            case .intelliJ(let lastOpened) = mark.purpose, let repository = mark.repository, let commit = mark.commit
        else { return nil }
        self.init(folder: folder, pr: mark.pr, repository: repository, commit: commit, lastOpened: lastOpened)
    }

    /// Writes the mark among git's own files for the worktree, where it isn't
    /// seen as a change, and git deletes it together with the worktree.
    func mark() throws {
        guard let metadata = Self.gitMetadata(of: folder) else { throw CocoaError(.fileNoSuchFile) }
        var mark =
            WorktreeMark(in: metadata)
            ?? WorktreeMark(purpose: .intelliJ(lastOpened: lastOpened), pr: pr, repository: repository)
        mark.purpose = .intelliJ(lastOpened: lastOpened)
        mark.commit = commit
        try mark.write(in: metadata)
    }

    /// Reads the `.git` file rather than asking git, which would answer for a
    /// repository further up when the folder isn't a worktree.
    private static func gitMetadata(of folder: URL) -> URL? {
        let prefix = "gitdir: "
        guard let link = try? String(contentsOf: folder.appending(path: ".git"), encoding: .utf8), link.hasPrefix(prefix) else {
            return nil
        }
        let path = link.dropFirst(prefix.count).trimmingCharacters(in: .newlines)
        let base = URL(filePath: folder.path(percentEncoded: false), directoryHint: .isDirectory)
        return URL(filePath: path, directoryHint: .isDirectory, relativeTo: base)
    }

    public mutating func markAsOpened(at date: Date = .now) throws {
        lastOpened = date
        try mark()
    }

    /// Whether IntelliJ may have the worktree open, as far as the app can tell.
    public func mayBeOpen(whileIntelliJRuns isIntelliJRunning: Bool, now: Date = .now) -> Bool {
        isIntelliJRunning && now.timeIntervalSince(lastOpened) < Self.keptWhileIntelliJRuns
    }

    public var exists: Bool {
        FileManager.default.fileExists(atPath: folder.path(percentEncoded: false))
    }

    /// Moves the worktree to the PR's newest commit, unless the user has changed something in it.
    @concurrent
    public mutating func update(to pr: PullRequest) async throws {
        guard pr.headCommit != commit, try await isUntouched() else { return }
        let head = try await Self.fetchHead(of: pr, into: repository)
        try await git().run(["checkout", "--quiet", "--detach", head])
        commit = head
        try mark()
    }

    /// Removes the worktree of a closed PR and returns whether it's gone. It
    /// stays when it has changes, or commits other than the PR's own.
    @concurrent
    public func remove(
        headOnGitHub: String, discarding discard: @Sendable (URL) throws -> Void = moveToTrash
    ) async throws -> Bool {
        if exists {
            guard try await [commit, headOnGitHub].contains(head()), try await !hasChanges() else { return false }
            try discard(folder)
        }
        _ = try? await Git(folder: repository.folder).run(["worktree", "remove", folder.path(percentEncoded: false)])
        return true
    }

    /// Files that git ignores aren't seen as changes, but may still be of use to the user.
    public static func moveToTrash(_ folder: URL) throws {
        try FileManager.default.trashItem(at: folder, resultingItemURL: nil)
    }

    private static func fetchHead(of pr: PullRequest, into repository: LocalRepository) async throws -> String {
        let (head, _) = try await PRCheckout.newestCommits(of: pr, from: repository)
        try await repository.fetch([head])
        return head
    }

    private func isUntouched() async throws -> Bool {
        let isOnBranch = (try? await git().run(["symbolic-ref", "--quiet", "HEAD"])) != nil
        guard !isOnBranch, try await head() == commit else { return false }
        return try await !hasChanges()
    }

    private func head() async throws -> String {
        try await git().run(["rev-parse", "HEAD"])
    }

    /// IntelliJ writes to `.idea` just by opening the project, so that doesn't count.
    private func hasChanges() async throws -> Bool {
        try await !git().run(["status", "--porcelain", "--", ".", ":(exclude).idea"]).isEmpty
    }

    private func git() async -> Git {
        await Git(folder: folder).withoutFilters()
    }
}
