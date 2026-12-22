import Foundation
import Observation
import PRApproverCore

/// Claude's reviews of pull requests. Reviews run one at a time, and finished
/// ones are saved so they are still there the next time the app opens.
@Observable
final class PRReviews {
    private(set) var reviews: [PullRequest.ID: PRReview]
    private(set) var failures: [PullRequest.ID: Failure] = [:]
    private(set) var reviewing: PullRequest.ID?
    /// What Claude has done and written so far in the review it's making.
    private(set) var activity: ClaudeActivity?
    private(set) var commenting: Set<FindingID> = []
    private(set) var commentErrors: [FindingID: String] = [:]
    private(set) var translating: Set<TranslationID> = []
    private(set) var translationErrors: [TranslationID: String] = [:]
    private(set) var translationActivities: [TranslationID: ClaudeActivity] = [:]
    /// The language each PR's review was last shown in, so a new review written in another one is translated.
    private var shownLanguages: [PullRequest.ID: ContentLanguage] = [:]
    private var queue: [PullRequest] = []
    private var worker: Task<Void, Never>?

    private static let archive = URL.appSupportFolder.appending(path: "reviews.json")

    struct Failure {
        let commit: String
        let message: String
        /// What Claude did and wrote before it failed.
        let activity: ClaudeActivity?
    }

    struct FindingID: Hashable {
        let pr: PullRequest.ID
        let index: Int
    }

    init() {
        reviews = (try? JSONDecoder().decode([PullRequest.ID: PRReview].self, from: Data(contentsOf: Self.archive))) ?? [:]
    }

    func isQueued(_ id: PullRequest.ID) -> Bool {
        queue.contains { $0.id == id }
    }

    /// Queues the PRs that have no review of their head commit, so a PR is
    /// reviewed again when it gets new commits. A PR whose review failed waits
    /// for a new commit, the next launch or Review Again.
    func reviewNew(_ prs: [PullRequest]) {
        for pr in prs where needsReview(pr) {
            if let queued = queue.firstIndex(where: { $0.id == pr.id }) {
                queue[queued] = pr
            } else {
                queue.append(pr)
            }
        }
        startIfIdle()
    }

    private func needsReview(_ pr: PullRequest) -> Bool {
        guard reviewing != pr.id,
            failures[pr.id]?.commit != pr.headCommit,
            !queue.contains(where: { $0.id == pr.id && $0.headCommit == pr.headCommit })
        else { return false }
        return reviews[pr.id]?.isOutdated(for: pr) ?? true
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
        shownLanguages = shownLanguages.filter { openPRs.contains($0.key) }
        let closed = reviews.keys.filter { !openPRs.contains($0) }
        guard !closed.isEmpty else { return }
        for pr in closed { reviews[pr] = nil }
        save()
    }

    /// Shows the PR's review in the language, which Claude translates it into when it was written in another.
    func show(_ pr: PullRequest.ID, in language: ContentLanguage) async {
        shownLanguages[pr] = language
        await translate(pr, to: language)
    }

    /// Asks Claude to translate the PR's review, unless it already has the language.
    func translate(_ pr: PullRequest.ID, to language: ContentLanguage) async {
        let id = TranslationID(pr: pr, language: language)
        guard let review = reviews[pr], !review.hasWording(in: language), translating.insert(id).inserted else { return }
        translationErrors[id] = nil
        defer {
            translating.remove(id)
            translationActivities[id] = nil
        }
        do {
            let translation = try await ClaudeReviewer.translate(review, to: language) { self.translationActivities[id] = $0 }
            guard reviews[pr]?.date == review.date else { return }
            try reviews[pr]?.add(translation, in: language)
            save()
        } catch {
            translationErrors[id] = error.localizedDescription
        }
    }

    /// Adds the finding, in the language it's shown in, to the user's pending
    /// review of the PR, on its line when it has one.
    func comment(on finding: FindingID, of pr: PullRequest, in language: ContentLanguage) async {
        guard let review = reviews[pr.id]?.in(language), review.findings.indices.contains(finding.index),
            review.findings[finding.index].comment == nil, !commenting.contains(finding)
        else { return }
        let published = review.findings[finding.index]
        commenting.insert(finding)
        commentErrors[finding] = nil
        defer { commenting.remove(finding) }
        do {
            let client = GitHubClient(token: try await GitHubToken.load())
            let url = try await client.comment(
                published.commentBody(in: language), on: pr, path: published.path, line: published.line, commit: review.commit
            )
            guard reviews[pr.id]?.date == review.date else { return }
            reviews[pr.id]?.findings[finding.index].comment = url
            save()
        } catch {
            commentErrors[finding] = error.localizedDescription
        }
    }

    /// Remembers the commit that fixes the finding, unless there's a new review by now.
    func markFixed(_ fix: PRFixes.FixID, in commit: URL) {
        guard reviews[fix.pr]?.date == fix.reviewDate else { return }
        reviews[fix.pr]?.findings[fix.finding].fixCommit = commit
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
        defer {
            reviewing = nil
            activity = nil
        }
        do {
            var review = try await ClaudeReviewer.review(pr, in: .chosen) { self.activity = $0 }
            review.activity = activity
            reviews[pr.id] = review
            failures[pr.id] = nil
            save()
            if let language = shownLanguages[pr.id] {
                Task { await translate(pr.id, to: language) }
            }
        } catch {
            failures[pr.id] = Failure(commit: pr.headCommit, message: error.localizedDescription, activity: activity)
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
