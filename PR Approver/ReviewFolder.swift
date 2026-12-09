import Foundation

enum ReviewFolderError: LocalizedError {
    case gitNotFound

    var errorDescription: String? {
        switch self {
        case .gitNotFound:
            "Couldn’t find git. Install the Xcode command line tools with `xcode-select --install`."
        }
    }
}

/// Everything Claude reads to review a pull request, laid out as the
/// pr-approver-review skill expects, so Claude needs no command line of its own.
/// Each repository keeps one folder, reused for its next PR.
struct ReviewFolder {
    let url: URL
    let commit: String

    private static let root = URL.appCachesFolder.appending(path: "Reviews", directoryHint: .isDirectory)

    static func prepare(for pr: PullRequest) async throws -> ReviewFolder {
        let gh = try CommandLineTool.gh()
        guard let git = CommandLineTool.locate("git") else { throw ReviewFolderError.gitNotFound }

        let folder = root.appending(path: pr.repository, directoryHint: .isDirectory)
        let checkout = folder.appending(path: "checkout", directoryHint: .isDirectory)
        if !FileManager.default.fileExists(atPath: checkout.appending(path: ".git").path) {
            try await clone(pr.repository, into: checkout, git: git, gh: gh)
        }

        let base = "refs/remotes/origin/\(pr.baseBranch)"
        let head = "refs/pull/\(pr.number)/head"
        try await git.output(["-C", checkout.path, "fetch", "--quiet", "--force", "origin",
                              "refs/heads/\(pr.baseBranch):\(base)", "\(head):\(head)"])
        try await git.output(["-C", checkout.path, "checkout", "--quiet", "--detach", "--force", head])
        try await git.output(["-C", checkout.path, "diff", "--output=\(folder.appending(path: "pr.diff").path)", "\(base)...HEAD"])
        let commit = try await git.output(["-C", checkout.path, "rev-parse", "HEAD"])

        let details = try await gh.output(["pr", "view", pr.url.absoluteString,
                                           "--json", "number,title,body,author,baseRefName,headRefOid,files"])
        try Data(details.utf8).write(to: folder.appending(path: "pr.json"))

        return ReviewFolder(url: folder, commit: commit)
    }

    /// A partial clone fetches file contents only for the commits that get checked
    /// out, and authenticates through gh the way `gh repo clone` does.
    private static func clone(_ repository: String, into checkout: URL, git: CommandLineTool, gh: CommandLineTool) async throws {
        let credentialHelper = "credential.https://github.com.helper"
        try FileManager.default.createDirectory(at: checkout.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            try await git.output([
                "clone", "--quiet", "--filter=blob:none", "--no-checkout",
                "--config", "\(credentialHelper)=",
                "--config", "\(credentialHelper)=!'\(gh.path)' auth git-credential",
                "https://github.com/\(repository).git", checkout.path,
            ])
        } catch {
            try? FileManager.default.removeItem(at: checkout)
            throw error
        }
    }
}
