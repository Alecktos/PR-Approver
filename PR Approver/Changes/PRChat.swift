import Foundation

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
