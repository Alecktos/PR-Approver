import Foundation

/// A conversation with Claude about one pull request.
public nonisolated struct PRChat: Codable, Sendable {
    public private(set) var session = UUID()
    public private(set) var messages: [Message] = []
    /// Whether Claude Code has saved the session, so the next message continues it.
    public private(set) var isStarted = false

    public init() {}

    public struct Message: Codable, Identifiable, Sendable {
        public let id: UUID
        public let author: Author
        public let text: String
        public let date: Date
        /// What the developer asked about. Nil for Claude's replies.
        public var subject: Subject?
        /// What Claude did on the way to its reply. Nil for the developer's messages, and replies from before it was saved.
        public var activity: ClaudeActivity?
    }

    /// What a question is about.
    public enum Subject: Codable, Hashable, Sendable {
        case pullRequest
        case codebase
        case file(path: String)
        case lines(Lines)
    }

    /// Lines picked in a file's diff.
    public struct Lines: Codable, Hashable, Sendable {
        public let path: String
        /// The positions of the first and last line in the file's diff.
        public let range: ClosedRange<Int>
        /// The line numbers as the developer sees them, such as `42–45`.
        public let numbers: String
        /// The lines as diff text, each marked `+`, `-` or a space.
        public let excerpt: String

        public init(path: String, range: ClosedRange<Int>, numbers: String, excerpt: String) {
            self.path = path
            self.range = range
            self.numbers = numbers
            self.excerpt = excerpt
        }
    }

    public enum Author: String, Codable, Sendable {
        case developer, claude
    }

    public var unanswered: Message? {
        messages.last.flatMap { $0.author == .developer ? $0 : nil }
    }

    public mutating func ask(_ text: String, about subject: Subject) {
        messages.append(Message(id: UUID(), author: .developer, text: text, date: .now, subject: subject))
    }

    /// Claude Code may have saved a session whose first run failed, so a retry starts a new one.
    public mutating func replaceUnstartedSession() {
        guard !isStarted else { return }
        session = UUID()
    }

    public mutating func addReply(_ text: String, activity: ClaudeActivity? = nil) {
        messages.append(Message(id: UUID(), author: .claude, text: text, date: .now, activity: activity?.withoutFinalText(text)))
        isStarted = true
    }
}
