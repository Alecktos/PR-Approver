import Foundation
import Observation
import PRApproverCore

/// Removes the worktrees the app no longer needs, again and again for as long as it runs.
@Observable
final class WorktreeCleaner {
    private(set) var lastRun: Run?
    private let worktrees: PRWorktrees
    private var cleaning: Task<Void, Never>?

    private static let interval = Duration.seconds(10 * 60)
    private static let archive = URL.appSupportFolder.appending(path: "worktree-cleaning.json")

    struct Run: Codable {
        let date: Date
        let removed: Int
        /// How many this run and all those before it have removed.
        let totalRemoved: Int
        /// Why some worktrees couldn't be looked into.
        let failure: String?
    }

    /// How many worktrees the app has on disk.
    struct Count: Equatable {
        let intelliJ: Int
        let temporary: Int

        var total: Int { intelliJ + temporary }

        static var current: Count {
            Demo.screen == nil
                ? Count(intelliJ: PRWorktree.all().count, temporary: PRCheckout.count())
                : Count(intelliJ: 0, temporary: 0)
        }
    }

    init(worktrees: PRWorktrees) {
        self.worktrees = worktrees
        lastRun = try? JSONDecoder().decode(Run.self, from: Data(contentsOf: Self.archive))
    }

    func start() {
        guard cleaning == nil, Demo.screen == nil else { return }
        cleaning = Task {
            while !Task.isCancelled {
                await clean()
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    private func clean() async {
        let temporary = await PRCheckout.removeFinished()
        let closed = await worktrees.removeClosed()
        let removed = temporary + closed.removed
        lastRun = Run(
            date: .now, removed: removed, totalRemoved: (lastRun?.totalRemoved ?? 0) + removed,
            failure: closed.failure?.localizedDescription
        )
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: Self.archive.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(lastRun).write(to: Self.archive, options: .atomic)
        } catch {
            print("Couldn’t save the last worktree cleaning: \(error)")
        }
    }
}
