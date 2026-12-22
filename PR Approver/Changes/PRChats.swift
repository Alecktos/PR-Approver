import Foundation
import Observation
import PRApproverCore

/// The conversations about pull requests, saved so they are still there the
/// next time the app opens.
@Observable
final class PRChats {
    private(set) var chats: [PullRequest.ID: PRChat]
    private(set) var answering: Set<PullRequest.ID> = []
    /// What Claude has done and written so far in the answers it's writing.
    private(set) var activities: [PullRequest.ID: ClaudeActivity] = [:]
    private(set) var failures: [PullRequest.ID: ClaudeFailure] = [:]

    private static let archive = URL.appSupportFolder.appending(path: "chats.json")

    init() {
        chats = (try? JSONDecoder().decode([PullRequest.ID: PRChat].self, from: Data(contentsOf: Self.archive))) ?? [:]
    }

    func ask(_ question: String, about subject: PRChat.Subject, in pr: PullRequest, review: PRReview?) {
        guard !answering.contains(pr.id) else { return }
        chats[pr.id, default: PRChat()].ask(question, about: subject)
        save()
        answer(pr, review: review)
    }

    /// Asks Claude again to answer the last message, after it failed to.
    func retry(_ pr: PullRequest, review: PRReview?) {
        guard !answering.contains(pr.id), chats[pr.id]?.unanswered != nil else { return }
        answer(pr, review: review)
    }

    func startOver(_ pr: PullRequest.ID) {
        guard !answering.contains(pr) else { return }
        chats[pr] = nil
        failures[pr] = nil
        save()
    }

    /// Drops the conversations about PRs that are no longer open.
    func keepOnly(_ openPRs: Set<PullRequest.ID>) {
        let closed = chats.keys.filter { !openPRs.contains($0) }
        guard !closed.isEmpty else { return }
        for pr in closed { chats[pr] = nil }
        save()
    }

    private func answer(_ pr: PullRequest, review: PRReview?) {
        guard let chat = chats[pr.id], let question = chat.unanswered else { return }
        answering.insert(pr.id)
        failures[pr.id] = nil
        Task {
            defer {
                answering.remove(pr.id)
                activities[pr.id] = nil
            }
            do {
                let message = ClaudePrompt.question(question.text, about: question.subject ?? .pullRequest)
                let session = ClaudeCode.Session(id: chat.session, isNew: !chat.isStarted)
                let reply = try await PRCheckout.using(pr) { checkout in
                    let prompt =
                        chat.isStarted
                        ? ClaudePrompt.continuing(with: message, checkout: checkout)
                        : ClaudePrompt.chatting(about: pr.url, review: review, checkout: checkout, firstMessage: message)
                    return try await ClaudeCode.reply(to: prompt, in: session, checkout: checkout) { self.activities[pr.id] = $0 }
                }
                guard chats[pr.id]?.session == chat.session else { return }
                chats[pr.id]?.addReply(reply, activity: activities[pr.id])
                save()
            } catch {
                chats[pr.id]?.replaceUnstartedSession()
                failures[pr.id] = ClaudeFailure(message: error.localizedDescription, activity: activities[pr.id])
            }
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: Self.archive.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(chats).write(to: Self.archive, options: .atomic)
        } catch {
            print("Couldn’t save chats: \(error)")
        }
    }
}
