import Foundation

nonisolated extension PRWorktree {
    private struct Archived: Decodable {
        let folder: URL
        let repository: LocalRepository
        let commit: String
    }

    /// Marks the worktrees that versions without marks kept in a file, and
    /// deletes the file. When they were last opened isn't
    /// known, so they count as opened now.
    public static func markArchived(in archive: URL) throws {
        guard let data = try? Data(contentsOf: archive) else { return }
        for (pr, archived) in try JSONDecoder().decode([PullRequest.ID: Archived].self, from: data) {
            let worktree = PRWorktree(
                folder: archived.folder, pr: pr, repository: archived.repository, commit: archived.commit, lastOpened: .now
            )
            // One that can't be marked is no longer a worktree, and mustn't keep the others from being marked.
            if PRWorktree(markedIn: worktree.folder) == nil { try? worktree.mark() }
        }
        try FileManager.default.removeItem(at: archive)
    }
}
