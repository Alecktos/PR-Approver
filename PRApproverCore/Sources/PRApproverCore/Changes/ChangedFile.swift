import Foundation

/// A file the pull request changes, with its diff as GitHub shows it.
public nonisolated struct ChangedFile: Identifiable, Hashable, Sendable {
    public let path: String
    public let previousPath: String?
    public let status: Status
    public let additions: Int
    public let deletions: Int
    /// Nil when GitHub shows no diff, as for binary files and very large diffs.
    public let lines: [DiffLine]?

    public var id: String { path }

    public enum Status: Hashable, Sendable {
        case added, removed, modified, renamed, other
    }
}

public nonisolated struct DiffLine: Hashable, Sendable {
    public let kind: Kind
    public let oldNumber: Int?
    public let newNumber: Int?
    public let text: String

    public enum Kind: Hashable, Sendable {
        case hunk, added, removed, context
    }

    public var number: Int? { newNumber ?? oldNumber }
}

nonisolated extension DiffLine {
    /// The lines of a unified diff patch, numbered as in the old and new file.
    public static func lines(ofPatch patch: String) -> [DiffLine] {
        var oldNumber = 0
        var newNumber = 0
        var lines: [DiffLine] = []
        for line in patch.split(separator: "\n", omittingEmptySubsequences: false) where !line.isEmpty {
            switch line.first {
            case "@":
                (oldNumber, newNumber) = hunkStart(line) ?? (oldNumber, newNumber)
                lines.append(DiffLine(kind: .hunk, oldNumber: nil, newNumber: nil, text: String(line)))
            case "+":
                lines.append(DiffLine(kind: .added, oldNumber: nil, newNumber: newNumber, text: String(line.dropFirst())))
                newNumber += 1
            case "-":
                lines.append(DiffLine(kind: .removed, oldNumber: oldNumber, newNumber: nil, text: String(line.dropFirst())))
                oldNumber += 1
            case "\\":
                continue
            default:
                lines.append(DiffLine(kind: .context, oldNumber: oldNumber, newNumber: newNumber, text: String(line.dropFirst())))
                oldNumber += 1
                newNumber += 1
            }
        }
        return lines
    }

    /// The first old and new line numbers of a hunk header such as `@@ -12,7 +12,9 @@ func f()`.
    private static func hunkStart(_ header: Substring) -> (old: Int, new: Int)? {
        let ranges = header.split(separator: " ").dropFirst().prefix(2)
        let starts = ranges.compactMap { $0.dropFirst().split(separator: ",").first.flatMap { Int($0) } }
        guard starts.count == 2 else { return nil }
        return (starts[0], starts[1])
    }
}

nonisolated extension [DiffLine] {
    /// The line numbers of the lines in the range, as the developer sees them, such as `42–45`.
    public func numbers(in range: ClosedRange<Int>) -> String? {
        let numbers = self[range].compactMap { $0.kind == .hunk ? nil : $0.number }
        guard let first = numbers.first, let last = numbers.last else { return nil }
        return first == last ? "\(first)" : "\(first)–\(last)"
    }
}

nonisolated extension DiffLine {
    /// The line as a diff shows it, marked `+`, `-` or a space.
    public var diffText: String {
        switch kind {
        case .added: "+\(text)"
        case .removed: "-\(text)"
        case .context, .hunk: " \(text)"
        }
    }
}

nonisolated extension DiffLine.Kind {
    public var side: DiffSide {
        switch self {
        case .hunk: .hunk
        case .added: .added
        case .removed: .removed
        case .context: .both
        }
    }
}
