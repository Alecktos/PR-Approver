import Foundation

enum ClaudeCodeError: LocalizedError {
    case claudeNotFound
    case failed(details: String)

    var errorDescription: String? {
        switch self {
        case .claudeNotFound:
            String(localized: "Couldn’t find Claude Code. Install it from https://claude.com/claude-code.", bundle: .module)
        case .failed(let details):
            String(localized: "Claude couldn’t finish.\n\(details)", bundle: .module)
        }
    }
}

/// Runs Claude Code on a pull request, allowed at most to read the PR and code on GitHub,
/// and a checkout of the PR, or to edit that checkout.
public enum ClaudeCode {
    enum Access {
        case readGitHub
        case readCheckout(PRCheckout)
        case editCheckout(PRCheckout)
        /// For work on text that's already in the prompt, such as translating it.
        case noTools

        static func readCode(in checkout: PRCheckout?) -> Access {
            checkout.map(Access.readCheckout) ?? .readGitHub
        }
    }

    /// A conversation that Claude Code saves between runs, so each run can continue it.
    public struct Session: Sendable {
        let id: UUID
        let isNew: Bool

        public init(id: UUID, isNew: Bool) {
            self.id = id
            self.isNew = isNew
        }

        var arguments: [String] {
            [isNew ? "--session-id" : "--resume", id.uuidString.lowercased()]
        }
    }

    static func structuredOutput<Content: Decodable>(prompt: String, schema: String, access: Access = .readGitHub) async throws -> Content {
        let output: Output<Content> = try await run(
            ["--no-session-persistence", "--json-schema", schema], access: access, prompt: prompt
        )
        guard let content = output.structuredOutput else { throw ClaudeCodeError.failed(details: output.result ?? "") }
        return content
    }

    /// Claude's answer to the prompt, as the next turn of the session.
    public static func reply(to prompt: String, in session: Session, checkout: PRCheckout?) async throws -> String {
        let output: Output<String> = try await run(session.arguments, access: .readCode(in: checkout), prompt: prompt)
        guard let reply = output.result, !reply.isEmpty else { throw ClaudeCodeError.failed(details: "") }
        return reply
    }

    private static func run<Content: Decodable>(_ arguments: [String], access: Access, prompt: String) async throws -> Output<Content> {
        guard let claude = CommandLineTool.locate("claude") else { throw ClaudeCodeError.claudeNotFound }
        try FileManager.default.createDirectory(at: workingFolder, withIntermediateDirectories: true)
        let result = try await claude.run(commandLine(arguments, access: access, prompt: prompt), in: workingFolder)

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let output = try? decoder.decode(Output<Content>.self, from: Data(result.standardOutput.utf8)) else {
            throw ClaudeCodeError.failed(details: [result.standardError, result.standardOutput].first { !$0.isEmpty } ?? "")
        }
        guard !output.isError else { throw ClaudeCodeError.failed(details: output.result ?? "") }
        return output
    }

    /// The tool options come first because they take lists, which would otherwise swallow the arguments after them.
    static func commandLine(_ arguments: [String], access: Access, prompt: String) -> [String] {
        commonArguments + toolArguments(for: access) + arguments + [prompt]
    }

    /// An empty folder, so that no project's settings or instructions apply.
    private static let workingFolder = URL.appCachesFolder.appending(path: "Claude", directoryHint: .isDirectory)

    /// Restricted mode leaves out the user's settings, whose permissions could
    /// allow more than the tool options below.
    private static let commonArguments = [
        "--print",
        "--restricted",
        "--strict-mcp-config",
        "--permission-mode", "dontAsk",
        "--output-format", "json",
    ]

    private static func toolArguments(for access: Access) -> [String] {
        switch access {
        case .readGitHub:
            ["--tools", "Bash"] + permissions()
        case .readCheckout(let checkout):
            ["--add-dir", checkout.folder.path(percentEncoded: false), "--tools", "Bash,Read,Grep,Glob"] + permissions()
        case .editCheckout(let checkout):
            ["--add-dir", checkout.folder.path(percentEncoded: false), "--tools", "Bash,Read,Grep,Glob,Edit,Write"]
                + permissions(
                    allowing: ["Edit(/\(checkout.code.path(percentEncoded: false))**)"],
                    // Git runs programs that its own files name.
                    denying: [".git", ".git/**", "**/.git", "**/.git/**"].map { "Edit(/\(checkout.code.path(percentEncoded: false))\($0))" }
                )
        case .noTools:
            ["--tools", ""]
        }
    }

    /// The PR's text and code come from other people and may try to instruct
    /// Claude, so the only commands it may run read code on GitHub: API calls
    /// must be GETs, and changing the method is denied.
    private static func permissions(allowing allowed: [String] = [], denying denied: [String] = []) -> [String] {
        [
            "--allowedTools",
            "Bash(gh pr view:*)", "Bash(gh pr diff:*)", "Bash(gh api --method GET repos/*)", "Bash(gh search code:*)",
        ] + allowed + [
            "--disallowedTools",
            "Bash(gh api *-X*)", "Bash(gh api *--method * --method*)", "Bash(gh api *--method=*)",
        ] + denied
    }

    private struct Output<Content: Decodable>: Decodable {
        let isError: Bool
        let result: String?
        let structuredOutput: Content?
    }
}
