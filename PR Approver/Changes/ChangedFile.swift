import Foundation

/// A file the pull request changes, with its diff as GitHub shows it.
struct ChangedFile: Identifiable, Hashable {
    let path: String
    let previousPath: String?
    let status: Status
    let additions: Int
    let deletions: Int
    /// Nil when GitHub shows no diff, as for binary files and very large diffs.
    let lines: [DiffLine]?

    var id: String { path }

    enum Status: Hashable {
        case added, removed, modified, renamed, other
    }
}

struct DiffLine: Hashable {
    let kind: Kind
    let oldNumber: Int?
    let newNumber: Int?
    let text: String

    enum Kind: Hashable {
        case hunk, added, removed, context
    }

    var number: Int? { newNumber ?? oldNumber }
}

extension DiffLine {
    /// The lines of a unified diff patch, numbered as in the old and new file.
    static func lines(ofPatch patch: String) -> [DiffLine] {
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

extension [DiffLine] {
    /// The line numbers of the lines in the range, as the developer sees them, such as `42–45`.
    func numbers(in range: ClosedRange<Int>) -> String? {
        let numbers = self[range].compactMap { $0.kind == .hunk ? nil : $0.number }
        guard let first = numbers.first, let last = numbers.last else { return nil }
        return first == last ? "\(first)" : "\(first)–\(last)"
    }
}

extension DiffLine {
    /// The line as a diff shows it, marked `+`, `-` or a space.
    var diffText: String {
        switch kind {
        case .added: "+\(text)"
        case .removed: "-\(text)"
        case .context, .hunk: " \(text)"
        }
    }
}
