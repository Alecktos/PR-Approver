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

    private static let checkouts = URL.appCachesFolder.appending(path: "Checkouts", directoryHint: .isDirectory)

    private static func code(in folder: URL) -> URL {
        folder.appending(path: "code", directoryHint: .isDirectory)
    }

    /// Gives the work a checkout of the PR and removes it afterwards. The
    /// checkout is nil when the user has no clone of the PR's repository, or the
    /// newest code can't be fetched into it, so the code has to be read on GitHub.
    @MainActor
    public static func using<Result>(_ pr: PullRequest, _ work: (PRCheckout?) async throws -> Result) async throws -> Result {
        await removeLeftovers()
        guard let repository = await LocalRepository.find(for: pr, in: RepositoryFolders.chosen),
            let checkout = await make(of: pr, from: repository)
        else { return try await work(nil) }
        do {
            let result = try await work(checkout)
            await remove(checkout.folder)
            return result
        } catch {
            await remove(checkout.folder)
            throw error
        }
    }

    static func newFolder() -> URL {
        checkouts.appending(path: "\(getpid())-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    static func make(of pr: PullRequest, from repository: LocalRepository) async -> PRCheckout? {
        let folder = newFolder()
        do {
            return try await make(of: pr, from: repository, in: folder)
        } catch {
            print("Couldn’t check out \(pr.url) from \(repository.folder.path()): \(error)")
            await remove(folder)
            return nil
        }
    }

    @concurrent
    static func make(of pr: PullRequest, from repository: LocalRepository, in folder: URL) async throws -> PRCheckout {
        let git = Git(folder: repository.folder)
        let (head, base) = try await newestCommits(of: pr, from: repository)
        // Fetching commits rather than branches leaves the clone's refs and FETCH_HEAD alone.
        try await git.run([
            "fetch", "--quiet", "--no-tags", "--no-write-fetch-head", "--no-recurse-submodules", repository.remote, head, base,
        ])
        let mergeBase = try await git.run(["merge-base", base, head])

        let checkout = PRCheckout(commit: head, folder: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try await git.run([
            "diff", "--no-ext-diff", "--no-textconv", "--no-color", "--src-prefix=a/", "--dst-prefix=b/",
            "--output=\(checkout.diff.path(percentEncoded: false))", mergeBase, head,
        ])
        try await git.withoutFilters().run([
            "worktree", "add", "--quiet", "--detach", checkout.code.path(percentEncoded: false), head,
        ])
        return checkout
    }

    private static func newestCommits(of pr: PullRequest, from repository: LocalRepository) async throws -> (head: String, base: String) {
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

    @concurrent
    static func remove(_ folder: URL) async {
        let code = code(in: folder)
        _ = try? await Git(folder: code).run(["worktree", "remove", "--force", code.path(percentEncoded: false)])
        try? FileManager.default.removeItem(at: folder)
    }

    /// Removes the checkouts of runs of the app that quit before they were done with them.
    @concurrent
    static func removeLeftovers(in checkouts: URL = checkouts) async {
        let folders = try? FileManager.default.contentsOfDirectory(at: checkouts, includingPropertiesForKeys: nil)
        for folder in folders ?? [] where !isInUse(folder) {
            await remove(folder)
        }
    }

    private static func isInUse(_ folder: URL) -> Bool {
        guard let owner = folder.lastPathComponent.split(separator: "-").first.flatMap({ pid_t($0) }) else { return false }
        return kill(owner, 0) == 0 || errno == EPERM
    }
}
