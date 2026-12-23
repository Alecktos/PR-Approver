import Foundation
import Observation
import PRApproverCore

/// The pull requests the user has opened in IntelliJ, each in a worktree that's
/// remembered until the PR is closed, so opening it again finds the same files.
@Observable
final class PRWorktrees {
    private(set) var opening: Set<PullRequest.ID> = []
    var failure: Failure?
    private var worktrees: [PullRequest.ID: PRWorktree]
    private var isRemovingClosed = false

    private static let archive = URL.appSupportFolder.appending(path: "worktrees.json")

    struct Failure {
        let message: String
        let isMissingClone: Bool
    }

    init() {
        worktrees = (try? JSONDecoder().decode([PullRequest.ID: PRWorktree].self, from: Data(contentsOf: Self.archive))) ?? [:]
    }

    func openInIntelliJ(_ pr: PullRequest) async {
        guard opening.insert(pr.id).inserted else { return }
        defer { opening.remove(pr.id) }
        do {
            let worktree = try await worktree(for: pr)
            worktrees[pr.id] = worktree
            save()
            try await IntelliJ.open(worktree.folder)
        } catch {
            failure = Failure(message: error.localizedDescription, isMissingClone: error is PRWorktreeError)
        }
    }

    private func worktree(for pr: PullRequest) async throws -> PRWorktree {
        if var worktree = worktrees[pr.id], worktree.exists {
            try await worktree.update(to: pr)
            return worktree
        }
        return try await PRWorktree.make(for: pr, clonesIn: RepositoryFolders.chosen)
    }

    /// Moves the worktrees of closed PRs to the Trash. A PR that's no longer
    /// listed can still be open, so GitHub is asked. Waits until IntelliJ has
    /// quit, since it may have them open.
    func removeClosed(except listedPRs: Set<PullRequest.ID>, client: GitHubClient) async {
        guard !isRemovingClosed, !IntelliJ.isRunning else { return }
        isRemovingClosed = true
        defer { isRemovingClosed = false }
        for (pr, worktree) in worktrees where !listedPRs.contains(pr) {
            do {
                guard let head = try await client.headIfClosed(pr), try await worktree.remove(headOnGitHub: head) else { continue }
                worktrees[pr] = nil
                save()
            } catch {
                print("Couldn’t remove \(worktree.folder.path()): \(error)")
            }
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: Self.archive.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(worktrees).write(to: Self.archive, options: .atomic)
        } catch {
            print("Couldn’t save worktrees: \(error)")
        }
    }
}
