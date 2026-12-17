import Foundation
import Observation

/// Claude's walkthroughs of pull requests, saved so they are still there the
/// next time the app opens.
@Observable
final class PRWalkthroughs {
    private(set) var walkthroughs: [PullRequest.ID: PRWalkthrough]
    private(set) var making: Set<PullRequest.ID> = []
    private(set) var failures: [PullRequest.ID: String] = [:]
    private(set) var translating: Set<TranslationID> = []
    private(set) var translationErrors: [TranslationID: String] = [:]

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
                walkthroughs[pr.id] = try await ClaudeWalkthrough.make(pr, in: .chosen)
                save()
            } catch {
                failures[pr.id] = error.localizedDescription
            }
        }
    }

    /// Asks Claude to translate the PR's walkthrough, unless it already has the language.
    func translate(_ pr: PullRequest.ID, to language: ContentLanguage) async {
        let id = TranslationID(pr: pr, language: language)
        guard let walkthrough = walkthroughs[pr], !walkthrough.hasWording(in: language), translating.insert(id).inserted else { return }
        translationErrors[id] = nil
        defer { translating.remove(id) }
        do {
            let translation = try await ClaudeWalkthrough.translate(walkthrough, to: language)
            guard walkthroughs[pr]?.date == walkthrough.date else { return }
            try walkthroughs[pr]?.add(translation, in: language)
            save()
        } catch {
            translationErrors[id] = error.localizedDescription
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
