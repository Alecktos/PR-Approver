import Foundation
import Observation

/// Claude's reviews of pull requests. Reviews run one at a time, and finished
/// ones are saved so they are still there the next time the app opens.
@Observable
final class PRReviews {
    private(set) var reviews: [PullRequest.ID: PRReview]
    private(set) var failures: [PullRequest.ID: String] = [:]
    private(set) var reviewing: PullRequest.ID?
    private var queue: [PullRequest] = []
    private var worker: Task<Void, Never>?

    private static let archive = URL.appSupportFolder.appending(path: "reviews.json")

    init() {
        reviews = (try? JSONDecoder().decode([PullRequest.ID: PRReview].self, from: Data(contentsOf: Self.archive))) ?? [:]
    }

    func isQueued(_ id: PullRequest.ID) -> Bool {
        queue.contains { $0.id == id }
    }

    /// Queues the PRs that have no review yet. A PR whose review failed waits
    /// for the next launch or for Review Again.
    func reviewNew(_ prs: [PullRequest]) {
        let unreviewed = prs.filter { pr in
            reviews[pr.id] == nil && failures[pr.id] == nil && reviewing != pr.id && !isQueued(pr.id)
        }
        queue.append(contentsOf: unreviewed)
        startIfIdle()
    }

    func reviewAgain(_ prs: [PullRequest]) {
        let ids = Set(prs.map(\.id))
        queue.removeAll { ids.contains($0.id) }
        failures = failures.filter { !ids.contains($0.key) }
        queue.append(contentsOf: prs.filter { $0.id != reviewing })
        startIfIdle()
    }

    /// Drops the reviews and queued reviews of PRs that are no longer open.
    func keepOnly(_ openPRs: Set<PullRequest.ID>) {
        queue.removeAll { !openPRs.contains($0.id) }
        let closed = reviews.keys.filter { !openPRs.contains($0) }
        guard !closed.isEmpty else { return }
        closed.forEach { reviews[$0] = nil }
        save()
    }

    private func startIfIdle() {
        guard worker == nil, !queue.isEmpty else { return }
        worker = Task {
            while !queue.isEmpty {
                await review(queue.removeFirst())
            }
            worker = nil
        }
    }

    private func review(_ pr: PullRequest) async {
        reviewing = pr.id
        defer { reviewing = nil }
        do {
            reviews[pr.id] = try await ClaudeReviewer.review(pr)
            save()
        } catch {
            failures[pr.id] = error.localizedDescription
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: Self.archive.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(reviews).write(to: Self.archive, options: .atomic)
        } catch {
            print("Couldn’t save reviews: \(error)")
        }
    }
}
