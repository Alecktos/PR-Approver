import Foundation

/// The newest code of a pull request, checked out from the user's own clone in
/// a temporary worktree. The clone's branches and working files stay as they are.
public nonisolated struct PRCheckout: Sendable {
    /// The PR's head commit on the remote when the checkout was made.
    let commit: String
    let folder: URL

    var code: URL { Self.code(in: folder) }
    var diff: URL { folder.appending(path: "changes.diff") }

    /// Asking for the newest commits is quick, and shows whether the remote answers before anything is fetched.
    private static let longestWaitForRemote = Duration.seconds(30)

    public static let checkouts = URL.appCachesFolder.appending(path: "Checkouts", directoryHint: .isDirectory)

    private static func code(in folder: URL) -> URL {
        folder.appending(path: "code", directoryHint: .isDirectory)
    }

    /// Gives the work a checkout of the PR, which is left to be removed afterwards. The
    /// checkout is nil when the user has no clone of the PR's repository, or the
    /// newest code can't be fetched into it, so the code has to be read on GitHub.
    @MainActor
    public static func using<Result>(_ pr: PullRequest, _ work: (PRCheckout?) async throws -> Result) async throws -> Result {
        guard let repository = await LocalRepository.find(for: pr, in: RepositoryFolders.chosen),
            let checkout = await make(of: pr, from: repository)
        else { return try await work(nil) }
        defer { finish(checkout.folder) }
        return try await work(checkout)
    }

    /// Makes a folder for a checkout, marked as in use by this run of the app.
    static func newFolder(for pr: PullRequest, in checkouts: URL = checkouts) throws -> URL {
        let name = "\(pr.repository.split(separator: "/").last ?? "")-\(pr.number)-\(UUID().uuidString)"
        let folder = checkouts.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try WorktreeMark(purpose: .temporary(user: .current), pr: pr.id).write(in: folder)
        return folder
    }

    /// Marks the checkout as no longer needed, for `removeFinished` to remove.
    static func finish(_ folder: URL) {
        guard var mark = WorktreeMark(in: folder) else { return }
        mark.purpose = .temporary(user: nil)
        do {
            try mark.write(in: folder)
        } catch {
            print("Couldn’t mark \(folder.path()) as finished: \(error)")
        }
    }

    static func make(of pr: PullRequest, from repository: LocalRepository) async -> PRCheckout? {
        do {
            let folder = try newFolder(for: pr)
            do {
                return try await make(of: pr, from: repository, in: folder)
            } catch {
                finish(folder)
                throw error
            }
        } catch {
            print("Couldn’t check out \(pr.url) from \(repository.folder.path()): \(error)")
            return nil
        }
    }

    @concurrent
    static func make(of pr: PullRequest, from repository: LocalRepository, in folder: URL) async throws -> PRCheckout {
        let git = Git(folder: repository.folder)
        let (head, base) = try await newestCommits(of: pr, from: repository)
        try await repository.fetch([head, base])
        let mergeBase = try await git.run(["merge-base", base, head])

        let checkout = PRCheckout(commit: head, folder: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try WorktreeMark(purpose: .temporary(user: .current), pr: pr.id, repository: repository, commit: head).write(in: folder)
        try await git.run([
            "diff", "--no-ext-diff", "--no-textconv", "--no-color", "--src-prefix=a/", "--dst-prefix=b/",
            "--output=\(checkout.diff.path(percentEncoded: false))", mergeBase, head,
        ])
        try await git.withoutFilters().run([
            "worktree", "add", "--quiet", "--detach", checkout.code.path(percentEncoded: false), head,
        ])
        return checkout
    }

    static func newestCommits(of pr: PullRequest, from repository: LocalRepository) async throws -> (head: String, base: String) {
        let headRef = "refs/pull/\(pr.number)/head"
        let baseRef = "refs/heads/\(pr.baseBranch)"
        let listing = try await Git(folder: repository.folder).run(
            ["ls-remote", repository.remote, headRef, baseRef], timeLimit: longestWaitForRemote
        )
        let commits = listing.split(separator: "\n").map { $0.split(separator: "\t") }.filter { $0.count == 2 }
        guard let head = commits.first(where: { $0[1] == headRef }), let base = commits.first(where: { $0[1] == baseRef }) else {
            throw GitError.failed(details: "The remote is missing \(headRef) or \(baseRef)")
        }
        return (String(head[0]), String(base[0]))
    }

    /// How many temporary worktrees there are, including those waiting to be removed.
    public static func count(in checkouts: URL = checkouts) -> Int {
        marked(in: checkouts).count
    }

    /// Removes the checkouts that are no longer needed, or whose app quit
    /// before it was done with them. Returns how many are gone.
    @concurrent
    public static func removeFinished(in checkouts: URL = checkouts) async -> Int {
        markThoseOfOlderVersions(in: checkouts)
        var removed = 0
        for (folder, mark) in marked(in: checkouts) {
            guard case .temporary(let user) = mark.purpose, user?.isRunning != true else { continue }
            if await remove(folder) { removed += 1 }
        }
        return removed
    }

    private static func remove(_ folder: URL) async -> Bool {
        let files = FileManager.default
        let code = code(in: folder)
        _ = try? await Git(folder: code).run(["worktree", "remove", "--force", code.path(percentEncoded: false)])
        do {
            // The code goes before the mark, so that a removal that fails is tried again.
            if files.fileExists(atPath: code.path(percentEncoded: false)) { try files.removeItem(at: code) }
            try files.removeItem(at: folder)
            return true
        } catch {
            print("Couldn’t remove \(folder.path()): \(error)")
            return false
        }
    }

    private static func marked(in checkouts: URL) -> [(folder: URL, mark: WorktreeMark)] {
        folders(in: checkouts).compactMap { folder in WorktreeMark(in: folder).map { (folder, $0) } }
    }

    private static func folders(in checkouts: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: checkouts, includingPropertiesForKeys: nil)) ?? []
    }

    /// Versions without marks named the folders `<process ID>-<UUID>`.
    private static func markThoseOfOlderVersions(in checkouts: URL) {
        for folder in folders(in: checkouts) where WorktreeMark(in: folder) == nil {
            let parts = folder.lastPathComponent.split(separator: "-", maxSplits: 1)
            guard parts.count == 2, let owner = pid_t(parts[0]), UUID(uuidString: String(parts[1])) != nil else { continue }
            try? WorktreeMark(purpose: .temporary(user: RunningProcess(id: owner)), pr: "").write(in: folder)
        }
    }
}
