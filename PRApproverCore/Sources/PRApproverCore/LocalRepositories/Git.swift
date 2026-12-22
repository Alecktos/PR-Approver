import Foundation

enum GitError: LocalizedError {
    case gitNotFound
    case failed(details: String)

    var errorDescription: String? {
        switch self {
        case .gitNotFound:
            String(localized: "Couldn’t find git. Install it with `xcode-select --install`.", bundle: .module)
        case .failed(let details):
            String(localized: "Git couldn’t finish.\n\(details)", bundle: .module)
        }
    }
}

/// Runs git in a folder, without anything that a repository's code or settings could make it execute.
nonisolated struct Git: Sendable {
    let folder: URL
    var options: [String] = []

    private static let safeOptions = [
        // A repository can keep its hooks among its files, where a PR can change them.
        "-c", "core.hooksPath=/dev/null",
        "-c", "core.fsmonitor=false",
        // Asked after the user's own credential helpers, for HTTPS remotes they haven't signed in to.
        "-c", "credential.helper=!gh auth git-credential",
    ]

    /// `LC_ALL` keeps git's messages in English, for the ones the app looks for.
    private static let environment = ["GIT_TERMINAL_PROMPT": "0", "LC_ALL": "C"]

    /// Long enough for a large clone or checkout, so only a git that hangs is stopped.
    private static let longestRun = Duration.seconds(10 * 60)

    @discardableResult
    func run(_ arguments: [String], timeLimit: Duration = longestRun) async throws -> String {
        guard let git = CommandLineTool.locate("git") else { throw GitError.gitNotFound }
        let result = try await git.run(
            ["-C", folder.path(percentEncoded: false)] + Self.safeOptions + options + arguments, environment: Self.environment,
            timeLimit: timeLimit
        )
        guard result.exitStatus == 0 else { throw GitError.failed(details: result.standardError) }
        return result.standardOutput
    }

    /// Git without the user's filters, such as Git LFS, which could run scripts
    /// from the PR or download large files.
    func withoutFilters() async -> Git {
        let settings = try? await run([
            "config", "--null", "--name-only", "--get-regexp", #"^filter\..*\.(smudge|clean|process|required)$"#,
        ])
        var git = self
        git.options += (settings ?? "").split(separator: "\0").flatMap { name in
            ["-c", name.hasSuffix(".required") ? "\(name)=false" : "\(name)="]
        }
        return git
    }
}
