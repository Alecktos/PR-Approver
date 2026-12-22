import Foundation

struct GitError: Error {
    let details: String
}

/// A clone of a pull request's repository on this Mac.
nonisolated struct LocalRepository: Sendable {
    let folder: URL
    let remote: String

    /// Deep enough for clones kept as `<root>/<host>/<owner>/<name>`.
    private static let searchDepth = 3

    /// Finds a clone in the folders that has the PR's repository as a remote.
    @concurrent
    static func find(for pr: PullRequest, in roots: [URL]) async -> LocalRepository? {
        let name = pr.repository.split(separator: "/").last.map(String.init) ?? ""
        let clones = roots.flatMap { clones(in: $0, depth: searchDepth) }
        let likelyFirst = clones.filter { $0.lastPathComponent == name } + clones.filter { $0.lastPathComponent != name }
        for clone in likelyFirst {
            if let remote = await remote(of: clone, for: pr) {
                return LocalRepository(folder: clone, remote: remote)
            }
        }
        return nil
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

    private static func remote(of clone: URL, for pr: PullRequest) async -> String? {
        let settings = try? await Git(folder: clone).run(["config", "--null", "--get-regexp", #"^remote\..*\.url$"#])
        for setting in (settings ?? "").split(separator: "\0") {
            let parts = setting.split(separator: "\n", maxSplits: 1)
            guard parts.count == 2, let address = RemoteAddress(String(parts[1])), address.isRepository(of: pr) else { continue }
            return String(parts[0].dropFirst("remote.".count).dropLast(".url".count))
        }
        return nil
    }
}

/// Runs git in a folder, without anything that a repository's code or settings could make it execute.
nonisolated struct Git: Sendable {
    let folder: URL

    /// A repository can keep its hooks among its files, where a PR can change them.
    private static let withoutHooks = ["-c", "core.hooksPath=/dev/null"]

    @discardableResult
    func run(_ arguments: [String]) async throws -> String {
        guard let git = CommandLineTool.locate("git") else { throw GitError(details: "git not found") }
        let result = try await git.run(
            ["-C", folder.path(percentEncoded: false)] + Self.withoutHooks + arguments, environment: ["GIT_TERMINAL_PROMPT": "0"]
        )
        guard result.exitStatus == 0 else { throw GitError(details: result.standardError) }
        return result.standardOutput
    }

    /// Options that turn off the user's filters, such as Git LFS, which could
    /// run scripts from the PR or download large files on checkout.
    func withoutFilters() async -> [String] {
        let settings = try? await run(["config", "--null", "--name-only", "--get-regexp", #"^filter\..*\.(smudge|process|required)$"#])
        return (settings ?? "").split(separator: "\0").flatMap { name in
            ["-c", name.hasSuffix(".required") ? "\(name)=false" : "\(name)="]
        }
    }
}
