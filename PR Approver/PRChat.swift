import Foundation
import Observation

/// A conversation with Claude about one pull request.
struct PRChat: Codable {
    private(set) var session = UUID()
    private(set) var messages: [Message] = []
    /// Whether Claude Code has saved the session, so the next message continues it.
    private(set) var isStarted = false

    struct Message: Codable, Identifiable {
        let id: UUID
        let author: Author
        let text: String
        let date: Date
        /// What the developer asked about. Nil for Claude's replies.
        var subject: Subject?
    }

    /// What a question is about.
    enum Subject: Codable, Hashable {
        case pullRequest
        case codebase
        case file(path: String)
        case lines(Lines)
    }

    /// Lines picked in a file's diff.
    struct Lines: Codable, Hashable {
        let path: String
        /// The positions of the first and last line in the file's diff.
        let range: ClosedRange<Int>
        /// The line numbers as the developer sees them, such as `42–45`.
        let numbers: String
        /// The lines as diff text, each marked `+`, `-` or a space.
        let excerpt: String
    }

    enum Author: String, Codable {
        case developer, claude
    }

    var unanswered: Message? {
        messages.last.flatMap { $0.author == .developer ? $0 : nil }
    }

    mutating func ask(_ text: String, about subject: Subject) {
        messages.append(Message(id: UUID(), author: .developer, text: text, date: .now, subject: subject))
    }

    /// Claude Code may have saved a session whose first run failed, so a retry starts a new one.
    mutating func replaceUnstartedSession() {
        guard !isStarted else { return }
        session = UUID()
    }

    mutating func addReply(_ text: String) {
        messages.append(Message(id: UUID(), author: .claude, text: text, date: .now))
        isStarted = true
    }
}

/// The conversations about pull requests, saved so they are still there the
/// next time the app opens.
@Observable
final class PRChats {
    private(set) var chats: [PullRequest.ID: PRChat]
    private(set) var answering: Set<PullRequest.ID> = []
    private(set) var failures: [PullRequest.ID: String] = [:]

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
        closed.forEach { chats[$0] = nil }
        save()
    }

    private func answer(_ pr: PullRequest, review: PRReview?) {
        guard let chat = chats[pr.id], let question = chat.unanswered else { return }
        answering.insert(pr.id)
        failures[pr.id] = nil
        Task {
            defer { answering.remove(pr.id) }
            do {
                let message = ClaudePrompt.question(question.text, about: question.subject ?? .pullRequest)
                let prompt = chat.isStarted ? message : ClaudePrompt.chatting(about: pr.url, review: review, firstMessage: message)
                let session = ClaudeCode.Session(id: chat.session, isNew: !chat.isStarted)
                let reply = try await ClaudeCode.reply(to: prompt, in: session)
                guard chats[pr.id]?.session == chat.session else { return }
                chats[pr.id]?.addReply(reply)
                save()
            } catch {
                chats[pr.id]?.replaceUnstartedSession()
                failures[pr.id] = error.localizedDescription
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
