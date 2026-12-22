import Foundation
import Observation
import PRApproverCore

/// Claude's walkthroughs of pull requests, saved so they are still there the
/// next time the app opens.
@Observable
final class PRWalkthroughs {
    private(set) var walkthroughs: [PullRequest.ID: PRWalkthrough]
    private(set) var making: Set<PullRequest.ID> = []
    /// What Claude has done and written so far in the walkthroughs it's making.
    private(set) var activities: [PullRequest.ID: ClaudeActivity] = [:]
    private(set) var failures: [PullRequest.ID: ClaudeFailure] = [:]
    private(set) var translating: Set<TranslationID> = []
    private(set) var translationErrors: [TranslationID: String] = [:]
    private(set) var translationActivities: [TranslationID: ClaudeActivity] = [:]
    /// The language each PR's walkthrough was last shown in, so a new one written in another is translated.
    private var shownLanguages: [PullRequest.ID: ContentLanguage] = [:]

    private static let archive = URL.appSupportFolder.appending(path: "walkthroughs.json")

    init() {
        walkthroughs = (try? JSONDecoder().decode([PullRequest.ID: PRWalkthrough].self, from: Data(contentsOf: Self.archive))) ?? [:]
    }

    /// Asks Claude for a walkthrough of the PR's head commit, replacing any earlier one when it's done.
    func make(_ pr: PullRequest) {
        guard making.insert(pr.id).inserted else { return }
        failures[pr.id] = nil
        Task {
            defer {
                making.remove(pr.id)
                activities[pr.id] = nil
            }
            do {
                var walkthrough = try await ClaudeWalkthrough.make(pr, in: .chosen) { self.activities[pr.id] = $0 }
                walkthrough.activity = activities[pr.id]
                walkthroughs[pr.id] = walkthrough
                save()
                if let language = shownLanguages[pr.id] {
                    Task { await translate(pr.id, to: language) }
                }
            } catch {
                failures[pr.id] = ClaudeFailure(message: error.localizedDescription, activity: activities[pr.id])
            }
        }
    }

    /// Shows the PR's walkthrough in the language, which Claude translates it into when it was written in another.
    func show(_ pr: PullRequest.ID, in language: ContentLanguage) async {
        shownLanguages[pr] = language
        await translate(pr, to: language)
    }

    /// Asks Claude to translate the PR's walkthrough, unless it already has the language.
    func translate(_ pr: PullRequest.ID, to language: ContentLanguage) async {
        let id = TranslationID(pr: pr, language: language)
        guard let walkthrough = walkthroughs[pr], !walkthrough.hasWording(in: language), translating.insert(id).inserted else { return }
        translationErrors[id] = nil
        defer {
            translating.remove(id)
            translationActivities[id] = nil
        }
        do {
            let translation = try await ClaudeWalkthrough.translate(walkthrough, to: language) { self.translationActivities[id] = $0 }
            guard walkthroughs[pr]?.date == walkthrough.date else { return }
            try walkthroughs[pr]?.add(translation, in: language)
            save()
        } catch {
            translationErrors[id] = error.localizedDescription
        }
    }

    /// Drops the walkthroughs of PRs that are no longer open.
    func keepOnly(_ openPRs: Set<PullRequest.ID>) {
        shownLanguages = shownLanguages.filter { openPRs.contains($0.key) }
        let closed = walkthroughs.keys.filter { !openPRs.contains($0) }
        guard !closed.isEmpty else { return }
        for pr in closed { walkthroughs[pr] = nil }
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
