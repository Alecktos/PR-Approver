import SwiftUI

/// The languages whose code is shown with syntax highlighting.
public nonisolated enum SyntaxLanguage: Sendable {
    case go, typeScript, javaScript, java, php, swift

    public init?(path: String) {
        guard let fileExtension = path.split(separator: "/").last?.split(separator: ".").last?.lowercased() else { return nil }
        switch fileExtension {
        case "go": self = .go
        case "ts", "tsx", "mts", "cts": self = .typeScript
        case "js", "jsx", "mjs", "cjs": self = .javaScript
        case "java": self = .java
        case "php": self = .php
        case "swift": self = .swift
        default: return nil
        }
    }

    /// The language named after the backticks that open a Markdown code block.
    public init?(fenceInfo: String) {
        switch fenceInfo.split(separator: " ").first?.lowercased() {
        case "go", "golang": self = .go
        case "ts", "typescript", "tsx": self = .typeScript
        case "js", "javascript", "jsx": self = .javaScript
        case "java": self = .java
        case "php": self = .php
        case "swift": self = .swift
        default: return nil
        }
    }

    fileprivate var lineComments: [String] {
        self == .php ? ["//", "#"] : ["//"]
    }

    /// Strings that may span lines, such as Go's raw strings and Swift's multiline strings.
    fileprivate var multilineQuotes: [String] {
        switch self {
        case .go, .typeScript, .javaScript: ["`"]
        case .java, .swift: ["\"\"\""]
        case .php: []
        }
    }

    fileprivate var quotes: [Character] {
        self == .swift ? ["\""] : ["\"", "'"]
    }

    /// Go's raw strings take backslashes as they are.
    fileprivate func hasEscapes(_ quote: String) -> Bool {
        !(self == .go && quote == "`")
    }

    fileprivate var attributePrefixes: Set<Character> {
        switch self {
        case .swift: ["@", "#"]
        case .java, .typeScript, .javaScript: ["@"]
        case .go, .php: []
        }
    }

    fileprivate func isKeyword(_ word: String) -> Bool {
        keywords.contains(self == .php ? word.lowercased() : word)
    }

    fileprivate func isBuiltInType(_ word: String) -> Bool {
        builtInTypes.contains(word)
    }

    private var keywords: Set<String> {
        switch self {
        case .go: Self.goKeywords
        case .typeScript: Self.javaScriptKeywords.union(Self.typeScriptKeywords)
        case .javaScript: Self.javaScriptKeywords
        case .java: Self.javaKeywords
        case .php: Self.phpKeywords
        case .swift: Self.swiftKeywords
        }
    }

    private var builtInTypes: Set<String> {
        switch self {
        case .go: Self.goTypes
        case .typeScript: Self.typeScriptTypes
        case .java: Self.javaTypes
        case .php: Self.phpTypes
        case .javaScript, .swift: []
        }
    }

    private static let goKeywords: Set<String> = [
        "break", "case", "chan", "const", "continue", "default", "defer", "else", "fallthrough", "for", "func", "go",
        "goto", "if", "import", "interface", "map", "package", "range", "return", "select", "struct", "switch", "type",
        "var", "true", "false", "nil", "iota",
    ]

    private static let goTypes: Set<String> = [
        "any", "bool", "byte", "complex64", "complex128", "error", "float32", "float64", "int", "int8", "int16", "int32",
        "int64", "rune", "string", "uint", "uint8", "uint16", "uint32", "uint64", "uintptr",
    ]

    private static let javaScriptKeywords: Set<String> = [
        "async", "await", "break", "case", "catch", "class", "const", "continue", "debugger", "default", "delete", "do",
        "else", "export", "extends", "finally", "for", "from", "function", "get", "if", "import", "in", "instanceof",
        "let", "new", "of", "return", "set", "static", "super", "switch", "this", "throw", "try", "typeof", "var", "void",
        "while", "with", "yield", "true", "false", "null", "undefined",
    ]

    private static let typeScriptKeywords: Set<String> = [
        "abstract", "as", "declare", "enum", "implements", "infer", "interface", "is", "keyof", "namespace", "override",
        "private", "protected", "public", "readonly", "satisfies", "type", "unique",
    ]

    private static let typeScriptTypes: Set<String> = [
        "any", "bigint", "boolean", "never", "number", "object", "string", "symbol", "unknown",
    ]

    private static let javaKeywords: Set<String> = [
        "abstract", "assert", "break", "case", "catch", "class", "const", "continue", "default", "do", "else", "enum",
        "extends", "final", "finally", "for", "goto", "if", "implements", "import", "instanceof", "interface", "native",
        "new", "non-sealed", "package", "permits", "private", "protected", "public", "record", "return", "sealed",
        "static", "strictfp", "super", "switch", "synchronized", "this", "throw", "throws", "transient", "try", "var",
        "void", "volatile", "while", "yield", "true", "false", "null",
    ]

    private static let javaTypes: Set<String> = ["boolean", "byte", "char", "double", "float", "int", "long", "short"]

    private static let phpKeywords: Set<String> = [
        "abstract", "and", "array", "as", "break", "callable", "case", "catch", "class", "clone", "const", "continue",
        "declare", "default", "do", "echo", "else", "elseif", "empty", "enum", "extends", "final", "finally", "fn", "for",
        "foreach", "function", "global", "goto", "if", "implements", "include", "include_once", "instanceof",
        "insteadof", "interface", "isset", "list", "match", "namespace", "new", "or", "print", "private", "protected",
        "public", "readonly", "require", "require_once", "return", "static", "switch", "throw", "trait", "try", "unset",
        "use", "var", "while", "xor", "yield", "true", "false", "null", "self", "parent",
    ]

    private static let phpTypes: Set<String> = [
        "bool", "float", "int", "iterable", "mixed", "never", "object", "string", "void",
    ]

    private static let swiftKeywords: Set<String> = [
        "actor", "any", "as", "associatedtype", "async", "await", "borrowing", "break", "case", "catch", "class",
        "consuming", "continue", "convenience", "default", "defer", "deinit", "didSet", "do", "dynamic", "else", "enum",
        "extension", "fallthrough", "fileprivate", "final", "for", "func", "get", "guard", "if", "import", "in",
        "indirect", "init", "inout", "internal", "is", "isolated", "lazy", "let", "macro", "mutating", "nonisolated",
        "nonmutating", "open", "operator", "override", "package", "precedencegroup", "private", "protocol", "public",
        "repeat", "required", "rethrows", "return", "self", "Self", "set", "some", "static", "struct", "subscript",
        "super", "switch", "throw", "throws", "try", "typealias", "unowned", "var", "weak", "where", "while", "willSet",
        "true", "false", "nil",
    ]
}

/// Colours code token by token. Comments and strings that span lines carry
/// over from one line to the next through `State`.
public nonisolated struct SyntaxHighlighter: Sendable {
    public let language: SyntaxLanguage

    public init(language: SyntaxLanguage) {
        self.language = language
    }

    enum State: Equatable {
        case code
        case blockComment
        case string(quote: String)
    }

    fileprivate enum Token {
        case plain, keyword, type, function, string, number, comment, attribute
    }

    func highlight(_ line: String, state: inout State) -> AttributedString {
        var scanner = LineScanner(characters: Array(line))
        var result = AttributedString()
        func emit(_ token: Token, from start: Int) {
            guard start < scanner.position else { return }
            var piece = AttributedString(String(scanner.characters[start..<scanner.position]))
            piece.mergeAttributes(token.attributes)
            result += piece
        }

        while !scanner.isAtEnd {
            let start = scanner.position
            switch state {
            case .blockComment:
                state = scanner.skip(past: "*/") ? .code : .blockComment
                emit(.comment, from: start)
                continue
            case .string(let quote):
                state = scanner.skipString(closedBy: quote, escapes: language.hasEscapes(quote)) ? .code : .string(quote: quote)
                emit(.string, from: start)
                continue
            case .code:
                break
            }

            if language.lineComments.contains(where: scanner.hasPrefix) {
                scanner.skipToEnd()
                emit(.comment, from: start)
            } else if scanner.hasPrefix("/*") {
                scanner.advance(by: 2)
                state = scanner.skip(past: "*/") ? .code : .blockComment
                emit(.comment, from: start)
            } else if let quote = language.multilineQuotes.first(where: scanner.hasPrefix) {
                scanner.advance(by: quote.count)
                state = scanner.skipString(closedBy: quote, escapes: language.hasEscapes(quote)) ? .code : .string(quote: quote)
                emit(.string, from: start)
            } else if let quote = scanner.current, language.quotes.contains(quote) {
                scanner.advance(by: 1)
                _ = scanner.skipString(closedBy: String(quote), escapes: true)
                emit(.string, from: start)
            } else if let first = scanner.current, first.isNumber {
                scanner.skip { $0.isHexDigit || $0 == "." || $0 == "_" || $0 == "x" || $0 == "X" || $0 == "o" || $0 == "b" }
                emit(.number, from: start)
            } else if let first = scanner.current, language.attributePrefixes.contains(first), scanner.peek(1)?.isIdentifierStart == true {
                scanner.advance(by: 1)
                scanner.skip(while: \.isIdentifierPart)
                emit(.attribute, from: start)
            } else if let first = scanner.current, first.isIdentifierStart {
                scanner.skip(while: \.isIdentifierPart)
                emit(token(for: String(scanner.characters[start..<scanner.position]), before: scanner.nextNonSpace), from: start)
            } else {
                scanner.advance(by: 1)
                emit(.plain, from: start)
            }
        }
        return result
    }

    private func token(for word: String, before next: Character?) -> Token {
        if language.isKeyword(word) { return .keyword }
        if language.isBuiltInType(word) { return .type }
        if next == "(" { return .function }
        if word.first?.isUppercase == true { return .type }
        return .plain
    }
}

nonisolated extension SyntaxHighlighter {
    /// Highlights a diff's lines, following the old file through removed lines
    /// and the new file through added ones, so that a comment opened on one side
    /// doesn't colour the other. A hunk starts both afresh.
    public func highlight(_ lines: [(side: DiffSide, text: String)]) -> [AttributedString] {
        var old = State.code
        var new = State.code
        return lines.map { side, text in
            switch side {
            case .hunk:
                old = .code
                new = .code
                return AttributedString(text)
            case .removed:
                return highlight(text, state: &old)
            case .added:
                return highlight(text, state: &new)
            case .both:
                _ = highlight(text, state: &old)
                return highlight(text, state: &new)
            }
        }
    }

    /// Highlights code without a diff, line by line.
    public func highlight(_ code: String) -> AttributedString {
        var state = State.code
        let lines = code.split(separator: "\n", omittingEmptySubsequences: false).map { highlight(String($0), state: &state) }
        return lines.dropFirst().reduce(lines.first ?? AttributedString()) { $0 + AttributedString("\n") + $1 }
    }
}

public nonisolated enum DiffSide: Sendable {
    case hunk, removed, added, both
}
nonisolated

    /// Colours that differ in lightness and style as well as hue: keywords are
    /// bold and comments italic, so they don't rely on telling hues apart.
    extension SyntaxHighlighter.Token
{
    fileprivate var attributes: AttributeContainer {
        var attributes = AttributeContainer()
        switch self {
        case .plain:
            break
        case .keyword:
            attributes.foregroundColor = .pink
            attributes.inlinePresentationIntent = .stronglyEmphasized
        case .type:
            attributes.foregroundColor = .teal
        case .function:
            attributes.foregroundColor = .indigo
        case .string:
            attributes.foregroundColor = .brown
        case .number:
            attributes.foregroundColor = .blue
        case .comment:
            attributes.foregroundColor = .gray
            attributes.inlinePresentationIntent = .emphasized
        case .attribute:
            attributes.foregroundColor = .purple
        }
        return attributes
    }
}

private nonisolated struct LineScanner {
    let characters: [Character]
    private(set) var position = 0

    init(characters: [Character]) {
        self.characters = characters
    }

    var isAtEnd: Bool { position >= characters.count }
    var current: Character? { peek(0) }

    var nextNonSpace: Character? {
        characters[position...].first { !$0.isWhitespace }
    }

    func peek(_ offset: Int) -> Character? {
        characters.indices.contains(position + offset) ? characters[position + offset] : nil
    }

    func hasPrefix(_ text: String) -> Bool {
        let text = Array(text)
        return characters.count - position >= text.count && Array(characters[position..<position + text.count]) == text
    }

    mutating func advance(by count: Int) {
        position = min(position + count, characters.count)
    }

    mutating func skipToEnd() {
        position = characters.count
    }

    mutating func skip(while belongs: (Character) -> Bool) {
        while let character = current, belongs(character) { position += 1 }
    }

    /// Moves past the text and returns true, or to the end of the line and returns false.
    mutating func skip(past text: String) -> Bool {
        while !isAtEnd {
            if hasPrefix(text) {
                advance(by: text.count)
                return true
            }
            position += 1
        }
        return false
    }

    /// Moves past the quote that closes a string, or to the end of the line when it stays open.
    mutating func skipString(closedBy quote: String, escapes: Bool) -> Bool {
        while !isAtEnd {
            if escapes, current == "\\" {
                advance(by: 2)
            } else if hasPrefix(quote) {
                advance(by: quote.count)
                return true
            } else {
                position += 1
            }
        }
        return false
    }
}
nonisolated

    extension Character
{
    fileprivate var isIdentifierStart: Bool { isLetter || self == "_" || self == "$" }
    fileprivate var isIdentifierPart: Bool { isIdentifierStart || isNumber }
}
