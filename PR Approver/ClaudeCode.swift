import Foundation

enum ClaudeCodeError: LocalizedError {
    case claudeNotFound
    case failed(details: String)

    var errorDescription: String? {
        switch self {
        case .claudeNotFound:
            String(localized: "Couldn’t find Claude Code. Install it from https://claude.com/claude-code.")
        case .failed(let details):
            String(localized: "Claude couldn’t finish.\n\(details)")
        }
    }
}

/// Runs Claude Code on a pull request, allowed at most to read the PR and code on GitHub.
enum ClaudeCode {
    enum Access {
        case readGitHub
        /// For work on text that's already in the prompt, such as translating it.
        case noTools
    }

    static func structuredOutput<Content: Decodable>(prompt: String, schema: String, access: Access = .readGitHub) async throws -> Content {
        guard let claude = CommandLineTool.locate("claude") else { throw ClaudeCodeError.claudeNotFound }
        try FileManager.default.createDirectory(at: workingFolder, withIntermediateDirectories: true)
        let result = try await claude.run(arguments(prompt: prompt, schema: schema, access: access), in: workingFolder)

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let output = try? decoder.decode(Output<Content>.self, from: Data(result.standardOutput.utf8)) else {
            throw ClaudeCodeError.failed(details: [result.standardError, result.standardOutput].first { !$0.isEmpty } ?? "")
        }
        guard !output.isError, let content = output.structuredOutput else {
            throw ClaudeCodeError.failed(details: output.result ?? "")
        }
        return content
    }

    /// An empty folder, so that no project's settings or instructions apply.
    private static let workingFolder = URL.appCachesFolder.appending(path: "Claude", directoryHint: .isDirectory)

    /// The PR's text and code come from other people and may try to instruct
    /// Claude, so the only commands it may run read code on GitHub: API calls
    /// must be GETs, and changing the method is denied. Restricted mode leaves
    /// out the user's settings, whose permissions could allow more.
    private static func arguments(prompt: String, schema: String, access: Access) -> [String] {
        [
            "--print",
            "--restricted",
            "--strict-mcp-config",
            "--no-session-persistence",
            "--permission-mode", "dontAsk",
        ]
        + toolArguments(for: access)
        + [
            "--output-format", "json",
            "--json-schema", schema,
            prompt,
        ]
    }

    private static func toolArguments(for access: Access) -> [String] {
        switch access {
        case .readGitHub:
            [
                "--tools", "Bash",
                "--allowedTools",
                "Bash(gh pr view:*)", "Bash(gh pr diff:*)", "Bash(gh api --method GET repos/*)", "Bash(gh search code:*)",
                "--disallowedTools",
                "Bash(gh api *-X*)", "Bash(gh api *--method * --method*)", "Bash(gh api *--method=*)",
            ]
        case .noTools:
            ["--tools", ""]
        }
    }

    private struct Output<Content: Decodable>: Decodable {
        let isError: Bool
        let result: String?
        let structuredOutput: Content?
    }
}
