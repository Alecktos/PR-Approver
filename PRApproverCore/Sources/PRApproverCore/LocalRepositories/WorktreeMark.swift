import Foundation

/// What the app writes down about each worktree it makes. Only worktrees with a
/// mark are ever removed, so the user's own are left alone wherever they are.
nonisolated struct WorktreeMark: Codable, Sendable {
    enum Purpose: Codable, Equatable, Sendable {
        /// Claude's to read or edit in. `user` is the process that needs it, or nil once it's no longer needed.
        case temporary(user: RunningProcess?)
        /// The user's to work in, until the PR is closed.
        case intelliJ(lastOpened: Date)
    }

    var purpose: Purpose
    let pr: PullRequest.ID
    /// Nil until the clone has been found or made.
    var repository: LocalRepository?
    /// The commit the app checked out.
    var commit: String?
    var created = Date.now

    private static let fileName = "pr-approver.json"

    init(purpose: Purpose, pr: PullRequest.ID, repository: LocalRepository? = nil, commit: String? = nil) {
        self.purpose = purpose
        self.pr = pr
        self.repository = repository
        self.commit = commit
    }

    init?(in folder: URL) {
        guard let data = try? Data(contentsOf: folder.appending(path: Self.fileName)),
            let mark = try? JSONDecoder().decode(WorktreeMark.self, from: data)
        else { return nil }
        self = mark
    }

    func write(in folder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: folder.appending(path: Self.fileName), options: .atomic)
    }
}
