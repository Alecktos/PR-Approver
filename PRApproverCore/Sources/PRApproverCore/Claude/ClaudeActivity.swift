import Foundation

/// What Claude Code has done and written so far in a run, for the user to follow while it works.
public nonisolated struct ClaudeActivity: Codable, Sendable {
    public typealias Handler = @MainActor (ClaudeActivity) -> Void

    public private(set) var entries: [Entry] = []
    private var checkout: PRCheckout?
    /// Which of the current message's blocks is the structured answer.
    private var answerBlock: Int?

    /// Only what it shows is saved, since the rest is about the run itself.
    private enum CodingKeys: CodingKey {
        case entries
    }

    public enum Entry: Codable, Equatable, Sendable {
        case step(Step)
        case text(String)
        case answer(StreamedAnswer)
    }

    /// Something Claude does with a tool. Paths are from the root of the PR's repository.
    public enum Step: Codable, Equatable, Sendable {
        case readDiff
        case read(path: String)
        case search(pattern: String)
        case findFiles(pattern: String)
        case edit(path: String)
        case run(command: String)
    }

    init(checkout: PRCheckout?, entries: [Entry] = []) {
        self.entries = entries
        self.checkout = checkout
    }

    /// Leaves out entries it can't read, so they never cost the user what they're saved with.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        entries = (try? container.decode([Entry].self, forKey: .entries)) ?? []
    }

    /// The activity without the text that ends it, for showing beside that text.
    func withoutFinalText(_ text: String) -> ClaudeActivity {
        var activity = self
        if case .text(let last) = entries.last,
            last.trimmingCharacters(in: .whitespacesAndNewlines) == text.trimmingCharacters(in: .whitespacesAndNewlines)
        {
            activity.entries.removeLast()
        }
        return activity
    }

    /// Takes in a line of Claude Code's `stream-json` output, and returns whether it added anything.
    mutating func add(line: String) -> Bool {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let line = try? decoder.decode(Line.self, from: Data(line.utf8)) else { return false }
        switch line.type {
        case "stream_event": return line.event.map { add($0) } ?? false
        case "assistant":
            let steps = (line.message?.content ?? []).compactMap(step)
            entries += steps.map(Entry.step)
            return !steps.isEmpty
        default: return false
        }
    }

    private mutating func add(_ event: Event) -> Bool {
        switch (event.type, event.contentBlock?.type, event.delta?.type) {
        case ("message_start", _, _):
            answerBlock = nil
            return false
        case ("content_block_start", "text", _):
            entries.append(.text(""))
            return false
        case ("content_block_start", "tool_use", _) where event.contentBlock?.name == "StructuredOutput":
            answerBlock = event.index
            // Claude writes the answer again when the first one doesn't follow the schema.
            entries.removeAll { if case .answer = $0 { true } else { false } }
            entries.append(.answer(StreamedAnswer()))
            return false
        case ("content_block_delta", _, "text_delta"):
            guard let text = event.delta?.text,
                let index = entries.lastIndex(where: { if case .text = $0 { true } else { false } }),
                case .text(let written) = entries[index]
            else { return false }
            entries[index] = .text(written + text)
            return true
        case ("content_block_delta", _, "input_json_delta") where event.index == answerBlock && answerBlock != nil:
            guard let json = event.delta?.partialJson,
                let index = entries.lastIndex(where: { if case .answer = $0 { true } else { false } }),
                case .answer(var answer) = entries[index]
            else { return false }
            answer.add(json)
            entries[index] = .answer(answer)
            return true
        default: return false
        }
    }

    private func step(_ block: Block) -> Step? {
        guard block.type == "tool_use", let input = block.input else { return nil }
        switch block.name {
        case "Read":
            guard let path = input.filePath else { return nil }
            return path == checkout?.diff.path(percentEncoded: false) ? .readDiff : .read(path: inRepository(path))
        case "Grep": return input.pattern.map { .search(pattern: $0) }
        case "Glob": return input.pattern.map { .findFiles(pattern: inRepository($0)) }
        case "Edit", "Write": return input.filePath.map { .edit(path: inRepository($0)) }
        case "Bash": return input.command.map { .run(command: $0) }
        default: return nil
        }
    }

    private func inRepository(_ path: String) -> String {
        guard let root = checkout?.code.path(percentEncoded: false), path.hasPrefix(root) else { return path }
        return String(path.dropFirst(root.count))
    }

    private struct Line: Decodable {
        let type: String
        let event: Event?
        let message: Message?
    }

    private struct Event: Decodable {
        let type: String
        let index: Int?
        let contentBlock: Block?
        let delta: Delta?
    }

    private struct Delta: Decodable {
        let type: String?
        let text: String?
        let partialJson: String?
    }

    private struct Message: Decodable {
        let content: [Block]
    }

    private struct Block: Decodable {
        let type: String
        let name: String?
        let input: Input?
    }

    private struct Input: Decodable {
        let filePath: String?
        let pattern: String?
        let command: String?
    }
}
