import Foundation

extension GitHubClient {
    /// The files the PR changes. GitHub lists at most 3,000 of them.
    public func changedFiles(of pr: PullRequest) async throws -> [ChangedFile] {
        var files: [ChangedFile] = []
        for page in 1...Self.maxChangedFilePages {
            let entries: [FileEntry] = try await get(
                "repos/\(pr.repository)/pulls/\(pr.number)/files",
                query: [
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
