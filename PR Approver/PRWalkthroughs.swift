import Foundation
import Observation

/// Claude's walkthroughs of pull requests, saved so they are still there the
/// next time the app opens.
@Observable
final class PRWalkthroughs {
    private(set) var walkthroughs: [PullRequest.ID: PRWalkthrough]
    private(set) var making: Set<PullRequest.ID> = []
    private(set) var failures: [PullRequest.ID: String] = [:]

    private static let archive = URL.appSupportFolder.appending(path: "walkthroughs.json")

    init() {
        walkthroughs = (try? JSONDecoder().decode([PullRequest.ID: PRWalkthrough].self, from: Data(contentsOf: Self.archive))) ?? [:]
    }

    /// Asks Claude for a walkthrough of the PR's head commit, replacing any earlier one when it's done.
    func make(_ pr: PullRequest) {
        guard making.insert(pr.id).inserted else { return }
        failures[pr.id] = nil
        Task {
            defer { making.remove(pr.id) }
            do {
                walkthroughs[pr.id] = try await ClaudeWalkthrough.make(pr)
                save()
            } catch {
                failures[pr.id] = error.localizedDescription
            }
        }
    }

    /// Drops the walkthroughs of PRs that are no longer open.
    func keepOnly(_ openPRs: Set<PullRequest.ID>) {
        let closed = walkthroughs.keys.filter { !openPRs.contains($0) }
        guard !closed.isEmpty else { return }
        closed.forEach { walkthroughs[$0] = nil }
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: Self.archive.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(walkthroughs).write(to: Self.archive, options: .atomic)
        } catch {
            print("Couldn’t save walkthroughs: \(error)")
        }
    }
}
