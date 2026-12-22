import Foundation

/// The prose in a structured answer, read from its JSON while Claude is still writing it.
public nonisolated struct StreamedAnswer: Codable, Equatable, Sendable {
    public private(set) var parts: [Part] = []

    private enum CodingKeys: CodingKey {
        case parts
    }

    public struct Part: Codable, Equatable, Sendable {
        public let isTitle: Bool
        public fileprivate(set) var text: String
    }

    /// The fields that hold text for the user, in the schemas for reviews, walkthroughs and fixes.
    private static let shownKeys: Set = [
        "summary", "overview", "title", "story", "details", "explanation", "watchFor", "fix", "commitMessage",
    ]

    private var key = ""
    /// The string being read, with its escapes.
    private var string = ""
    /// What came between the last string and this one: only a colon when that one was this one's key.
    private var separator = ""
    private var isInString = false
    private var isEscaped = false
    private var isValue = false

    private var isShown: Bool { isValue && Self.shownKeys.contains(key) }

    mutating func add(_ json: String) {
        for character in json.unicodeScalars {
            if !isInString {
                if character == "\"" {
                    startString()
                } else if !character.properties.isWhitespace {
                    separator.unicodeScalars.append(character)
                }
            } else if character == "\"", !isEscaped {
                endString()
            } else {
                isEscaped = character == "\\" && !isEscaped
                string.unicodeScalars.append(character)
            }
        }
        if isInString { showString() }
    }

    private mutating func startString() {
        isInString = true
        isValue = separator == ":"
        string = ""
        if isShown { parts.append(Part(isTitle: key == "title", text: "")) }
    }

    private mutating func endString() {
        showString()
        if !isValue { key = Self.unescaped(string) }
        isInString = false
        separator = ""
    }

    private mutating func showString() {
        guard isShown else { return }
        parts[parts.count - 1].text = Self.unescaped(string)
    }

    /// Two escaped halves of an emoji, such as `\ud83d\ude00`.
    private static let longestEscape = 12

    /// Reads the JSON string's escapes, leaving out one that's cut off at the end.
    private static func unescaped(_ string: String) -> String {
        guard string.contains("\\") else { return string }
        for cutOff in 0...longestEscape {
            let json = "\"\(String(string.unicodeScalars.dropLast(cutOff)))\""
            if let text = try? JSONDecoder().decode(String.self, from: Data(json.utf8)) { return text }
        }
        return ""
    }
}
