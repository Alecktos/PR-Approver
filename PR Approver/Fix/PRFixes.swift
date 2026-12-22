import Foundation
import Observation
import PRApproverCore

/// Fixes that Claude makes for its findings, from the first edit until the
/// user has pushed or discarded them. They're gone when the app quits.
@Observable
final class PRFixes {
    private(set) var fixes: [FixID: Fix] = [:]
    /// What Claude has done and written so far in the fixes it's making.
    private(set) var activities: [FixID: ClaudeActivity] = [:]
    private var workspaces: [FixID: FixWorkspace] = [:]
    private let reviews: PRReviews

    /// Names the finding by its review too, since a new review has other findings.
    struct FixID: Hashable, Codable {
        let pr: PullRequest.ID
        let reviewDate: Date
        let finding: Int
    }

    struct Fix {
        let finding: PRReview.Finding
        let reviewedCommit: String
        let language: ContentLanguage
        var state = State.making
        /// Why the last try to push it failed.
        var pushError: String?
        /// What Claude did and wrote while making it, once it's done or has failed.
        var activity: ClaudeActivity?
    }

    enum State {
        case making
        case failed(String)
        case ready(PRFix)
        case pushing(PRFix)
        case pushed(PRFix, commit: URL)
    }

    init(reviews: PRReviews) {
        self.reviews = reviews
        if let demo = Demo.fix {
            let id = FixID(pr: demo.pr, reviewDate: demo.review.date, finding: demo.finding)
            fixes[id] = Fix(
                finding: demo.review.findings[demo.finding], reviewedCommit: demo.review.commit, language: demo.review.language,
                state: .ready(demo.fix), activity: demo.review.activity
            )
        }
    }

    /// Asks Claude to fix the finding, unless there's already a fix for it.
    func start(_ id: FixID, for finding: PRReview.Finding, in review: PRReview, of pr: PullRequest) {
        guard fixes[id] == nil else { return }
        fixes[id] = Fix(finding: finding, reviewedCommit: review.commit, language: review.language)
        make(id, of: pr)
    }

    /// Throws the fix away and asks Claude for a new one, on the PR's newest commit.
    func makeAgain(_ id: FixID, of pr: PullRequest) {
        switch fixes[id]?.state {
        case .failed, .ready:
            fixes[id]?.state = .making
            fixes[id]?.pushError = nil
            fixes[id]?.activity = nil
            make(id, of: pr)
        case .making, .pushing, .pushed, nil: break
        }
    }

    private func make(_ id: FixID, of pr: PullRequest) {
        guard let fix = fixes[id] else { return }
        Task {
            defer {
                fixes[id]?.activity = activities[id]
                activities[id] = nil
            }
            await closeWorkspace(of: id)
            do {
                let workspace = try await FixWorkspace.open(for: pr)
                workspaces[id] = workspace
                let made = try await ClaudeFixer.fix(
                    fix.finding, reviewedAt: fix.reviewedCommit, in: workspace, language: fix.language
                ) { self.activities[id] = $0 }
                fixes[id]?.state = .ready(made)
            } catch {
                await closeWorkspace(of: id)
                fixes[id]?.state = .failed(error.localizedDescription)
            }
        }
    }

    /// Commits the fix and pushes it to the PR. Returns whether it got there.
    func push(_ id: FixID, message: String) async -> Bool {
        guard case .ready(let made) = fixes[id]?.state, let workspace = workspaces[id] else { return false }
        fixes[id]?.state = .pushing(made)
        fixes[id]?.pushError = nil
        do {
            let commit = try await workspace.push(message: message)
            fixes[id]?.state = .pushed(made, commit: commit)
            reviews.markFixed(id, in: commit)
            await closeWorkspace(of: id)
            return true
        } catch {
            fixes[id]?.state = .ready(made)
            fixes[id]?.pushError = error.localizedDescription
            return false
        }
    }

    func discard(_ id: FixID) {
        switch fixes[id]?.state {
        case .making, .pushing, nil: return
        case .failed, .ready, .pushed:
            fixes[id] = nil
            Task { await closeWorkspace(of: id) }
        }
    }

    /// Discards the fixes of PRs that are no longer open.
    func keepOnly(_ openPRs: Set<PullRequest.ID>) {
        for id in fixes.keys where !openPRs.contains(id.pr) { discard(id) }
    }

    private func closeWorkspace(of id: FixID) async {
        await workspaces.removeValue(forKey: id)?.close()
    }
}
