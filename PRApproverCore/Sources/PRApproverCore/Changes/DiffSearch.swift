import Foundation

/// A line of a changed file's diff that holds what the developer looks for.
public nonisolated struct DiffMatch: Hashable, Sendable {
    public let path: String
    /// The line's index among the file's diff lines.
    public let line: Int

    public init(path: String, line: Int) {
        self.path = path
        self.line = line
    }
}

nonisolated extension [ChangedFile] {
    /// The files whose path or diff holds the query.
    public func matching(_ query: SearchQuery) -> [ChangedFile] {
        filter { file in
            query.matches(file.path) || file.lines?.contains { query.matches($0.text) } == true
        }
    }

    /// The diff lines that hold the query, file by file in the order the file tree lists them.
    public func matches(of query: SearchQuery) -> [DiffMatch] {
        guard !query.isEmpty else { return [] }
        return FileTreeNode.tree(of: self).flatMap(\.files).flatMap { file in
            let lines = file.lines ?? []
            return lines.indices.filter { query.matches(lines[$0].text) }.map { DiffMatch(path: file.path, line: $0) }
        }
    }
}

nonisolated extension FileTreeNode {
    /// The files in this folder and its subfolders, or this file, in the order the tree lists them.
    public var files: [ChangedFile] {
        if let file { return [file] }
        return (children ?? []).flatMap(\.files)
    }
}
