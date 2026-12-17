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

extension GitHubClient {
    /// The files the PR changes. GitHub lists at most 3,000 of them.
    func changedFiles(of pr: PullRequest) async throws -> [ChangedFile] {
        var files: [ChangedFile] = []
        for page in 1...Self.maxChangedFilePages {
            let entries: [FileEntry] = try await get("repos/\(pr.repository)/pulls/\(pr.number)/files", query: [
                URLQueryItem(name: "per_page", value: String(Self.changedFilesPerPage)),
                URLQueryItem(name: "page", value: String(page)),
            ])
            files += entries.map(\.changedFile)
            if entries.count < Self.changedFilesPerPage { break }
        }
        return files
    }

    private static let changedFilesPerPage = 100
    private static let maxChangedFilePages = 30

    private func get<Response: Decodable>(_ path: String, query: [URLQueryItem]) async throws -> Response {
        let url = URL(string: "https://api.github.com/\(path)")!.appending(queryItems: query)
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        let (body, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw GitHubAPIError.unauthorized }
        guard (200..<300).contains(status) else { throw GitHubAPIError.http(status: status) }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Response.self, from: body)
    }
}

private struct FileEntry: Decodable {
    let filename: String
    let previousFilename: String?
    let status: String
    let additions: Int
    let deletions: Int
    let patch: String?

    var changedFile: ChangedFile {
        ChangedFile(
            path: filename,
            previousPath: previousFilename,
            status: fileStatus,
            additions: additions,
            deletions: deletions,
            lines: patch.map(DiffLine.lines(ofPatch:))
        )
    }

    private var fileStatus: ChangedFile.Status {
        switch status {
        case "added": .added
        case "removed": .removed
        case "modified", "changed": .modified
        case "renamed": .renamed
        default: .other
        }
    }
}

/// A folder or file in the tree of changed files. Folders with a single
/// subfolder are merged into one row, as GitHub does.
struct FileTreeNode: Identifiable, Hashable {
    let id: String
    let name: String
    let file: ChangedFile?
    let children: [FileTreeNode]?

    static func tree(of files: [ChangedFile]) -> [FileTreeNode] {
        nodes(for: files.map { ($0.path.split(separator: "/"), $0) }, under: "")
    }

    private static func nodes(for entries: [(components: [Substring], file: ChangedFile)], under folder: String) -> [FileTreeNode] {
        let byFirstComponent = Dictionary(grouping: entries) { String($0.components[0]) }
        let nodes = byFirstComponent.map { name, entries -> FileTreeNode in
            let path = folder + name
            if entries.count == 1, entries[0].components.count == 1 {
                return FileTreeNode(id: path, name: name, file: entries[0].file, children: nil)
            }
            let children = nodes(for: entries.map { (Array($0.components.dropFirst()), $0.file) }, under: path + "/")
            return FileTreeNode(id: path, name: name, file: nil, children: children).mergingSingleSubfolder()
        }
        return nodes.sorted { first, second in
            guard (first.file == nil) == (second.file == nil) else { return first.file == nil }
            return first.name.lowercased() < second.name.lowercased()
        }
    }

    private func mergingSingleSubfolder() -> FileTreeNode {
        guard let children, children.count == 1, let only = children.first, only.file == nil else { return self }
        return FileTreeNode(id: only.id, name: "\(name)/\(only.name)", file: nil, children: only.children)
    }
}
