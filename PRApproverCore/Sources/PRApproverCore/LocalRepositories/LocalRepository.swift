import Foundation

/// A clone of a pull request's repository on this Mac.
nonisolated struct LocalRepository: Codable, Sendable {
    let folder: URL
    let remote: String
    let url: String

    /// Deep enough for clones kept as `<root>/<host>/<owner>/<name>`.
    private static let searchDepth = 3

    /// Finds a clone in the folders that has the PR's repository as a remote.
    @concurrent
    static func find(for pr: PullRequest, in roots: [URL]) async -> LocalRepository? {
        let name = pr.repository.split(separator: "/").last.map(String.init) ?? ""
        let clones = roots.flatMap { clones(in: $0, depth: searchDepth) }
        let likelyFirst = clones.filter { $0.lastPathComponent == name } + clones.filter { $0.lastPathComponent != name }
        for clone in likelyFirst {
            if let (remote, url) = await remote(of: clone, for: pr) {
                return LocalRepository(folder: clone, remote: remote, url: url)
            }
        }
        return nil
    }

    /// Clones the PR's repository from GitHub into the folder, leaving out file
    /// contents until git needs them, for users without a clone of their own.
    static func clone(for pr: PullRequest, into folder: URL) async throws -> LocalRepository {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let clone = folder.appending(path: "clone", directoryHint: .isDirectory)
        let url = try pr.cloneURL(of: pr.repository)
        try await Git(folder: folder).run([
            "clone", "--quiet", "--filter=blob:none", "--no-checkout", "--no-tags", url, clone.path(percentEncoded: false),
        ])
        return LocalRepository(folder: clone, remote: "origin", url: url)
    }

    /// Fetching commits rather than branches leaves the clone's refs and FETCH_HEAD alone.
    func fetch(_ commits: [String]) async throws {
        try await Git(folder: folder).run(
            ["fetch", "--quiet", "--no-tags", "--no-write-fetch-head", "--no-recurse-submodules", remote] + commits
        )
    }

    private static func clones(in folder: URL, depth: Int) -> [URL] {
        let files = FileManager.default
        if files.fileExists(atPath: folder.appending(path: ".git").path(percentEncoded: false)) { return [folder] }
        guard depth > 0 else { return [] }
        let contents = try? files.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]
        )
        return (contents ?? [])
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.path() < $1.path() }
            .flatMap { clones(in: $0, depth: depth - 1) }
    }

    private static func remote(of clone: URL, for pr: PullRequest) async -> (name: String, url: String)? {
        let settings = try? await Git(folder: clone).run(["config", "--null", "--get-regexp", #"^remote\..*\.url$"#])
        for setting in (settings ?? "").split(separator: "\0") {
            let parts = setting.split(separator: "\n", maxSplits: 1)
            guard parts.count == 2, let address = RemoteAddress(String(parts[1])), address.isRepository(of: pr) else { continue }
            return (String(parts[0].dropFirst("remote.".count).dropLast(".url".count)), String(parts[1]))
        }
        return nil
    }
}

extension PullRequest {
    /// The HTTPS address of a repository on the PR's host, which git signs in to through gh.
    nonisolated func cloneURL(of repository: String) throws -> String {
        guard let host = url.host() else { throw GitError.failed(details: url.absoluteString) }
        return "https://\(host)/\(repository).git"
    }
}
