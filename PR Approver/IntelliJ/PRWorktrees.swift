import Foundation
import Observation
import PRApproverCore

/// The pull requests the user has opened in IntelliJ, each in a worktree that's
/// kept until the PR is closed, so opening it again finds the same files.
@Observable
final class PRWorktrees {
    private(set) var opening: Set<PullRequest.ID> = []
    var failure: Failure?
    private var removals: [PullRequest.ID: Task<Bool, Error>] = [:]

    struct Failure {
        let message: String
        let isMissingClone: Bool
    }

    init() {
        do {
            try PRWorktree.markArchived(in: .appSupportFolder.appending(path: "worktrees.json"))
        } catch {
            print("Couldn’t mark the worktrees of an older version: \(error)")
        }
    }

    func openInIntelliJ(_ pr: PullRequest) async {
        guard opening.insert(pr.id).inserted else { return }
        defer { opening.remove(pr.id) }
        _ = await removals[pr.id]?.result
        do {
            var worktree = try await worktree(for: pr)
            try worktree.markAsOpened()
            try await IntelliJ.open(worktree.folder)
        } catch {
            failure = Failure(message: error.localizedDescription, isMissingClone: error is PRWorktreeError)
        }
    }

    private func worktree(for pr: PullRequest) async throws -> PRWorktree {
        if var worktree = PRWorktree.existing(for: pr) {
            try await worktree.update(to: pr)
            return worktree
        }
        return try await PRWorktree.make(for: pr, clonesIn: RepositoryFolders.chosen)
    }

    /// Moves the worktrees of closed PRs to the Trash, except those that
    /// IntelliJ may have open. Returns how many are gone, and why any
    /// couldn't be looked into.
    func removeClosed() async -> (removed: Int, failure: Error?) {
        let candidates = PRWorktree.all().filter(isUnused)
        guard !candidates.isEmpty else { return (0, nil) }
        var removed = 0
        var failure: Error?
        do {
            let client = GitHubClient(token: try await GitHubToken.load())
            for candidate in candidates {
                do {
                    guard let head = try await client.headIfClosed(candidate.pr) else { continue }
                    if try await remove(candidate, headOnGitHub: head) { removed += 1 }
                } catch {
                    print("Couldn’t remove \(candidate.folder.path()): \(error)")
                    failure = error
                }
            }
        } catch {
            failure = error
        }
        return (removed, failure)
    }

    /// Looks at the worktree again first, since the user may have opened it while GitHub answered.
    private func remove(_ candidate: PRWorktree, headOnGitHub head: String) async throws -> Bool {
        guard let worktree = PRWorktree(markedIn: candidate.folder), isUnused(worktree) else { return false }
        let removal = Task { try await worktree.remove(headOnGitHub: head) }
        removals[worktree.pr] = removal
        defer { removals[worktree.pr] = nil }
        return try await removal.value
    }

    private func isUnused(_ worktree: PRWorktree) -> Bool {
        !opening.contains(worktree.pr) && !worktree.mayBeOpen(whileIntelliJRuns: IntelliJ.isRunning)
    }
}
