import Foundation

enum ClaudeReviewError: LocalizedError {
    case claudeNotFound
    case failed(details: String)

    var errorDescription: String? {
        switch self {
        case .claudeNotFound:
            "Couldn’t find Claude Code. Install it from https://claude.com/claude-code."
        case .failed(let details):
            "Claude couldn’t review the PR.\n\(details)"
        }
    }
}

/// Reviews pull requests with Claude Code.
enum ClaudeReviewer {
    static func review(_ pr: PullRequest) async throws -> PRReview {
        guard let claude = CommandLineTool.locate("claude") else { throw ClaudeReviewError.claudeNotFound }
        try FileManager.default.createDirectory(at: workingFolder, withIntermediateDirectories: true)
        let result = try await claude.run(arguments(reviewing: pr), in: workingFolder)

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let output = try? decoder.decode(Output.self, from: Data(result.standardOutput.utf8)) else {
            throw ClaudeReviewError.failed(details: [result.standardError, result.standardOutput].first { !$0.isEmpty } ?? "")
        }
        guard !output.isError, let review = output.structuredOutput else {
            throw ClaudeReviewError.failed(details: output.result ?? "")
        }
        return PRReview(commit: pr.headCommit, date: .now, summary: review.summary, findings: review.findings)
    }

    /// An empty folder, so that no project's settings or instructions apply.
    private static let workingFolder = URL.appCachesFolder.appending(path: "Claude", directoryHint: .isDirectory)

    /// The PR's text and code come from other people and may try to instruct
    /// Claude, so the only commands it may run read code on GitHub: API calls
    /// must be GETs, and changing the method is denied. Restricted mode leaves
    /// out the user's settings, whose permissions could allow more.
    private static func arguments(reviewing pr: PullRequest) -> [String] {
        [
            "--print",
            "--restricted",
            "--strict-mcp-config",
            "--no-session-persistence",
            "--permission-mode", "dontAsk",
            "--tools", "Bash",
            "--allowedTools",
            "Bash(gh pr view:*)", "Bash(gh pr diff:*)", "Bash(gh api --method GET repos/*)", "Bash(gh search code:*)",
            "--disallowedTools",
            "Bash(gh api *-X*)", "Bash(gh api *--method * --method*)", "Bash(gh api *--method=*)",
            "--output-format", "json",
            "--json-schema", outputSchema,
            ReviewPrompt.reviewing(pr.url),
        ]
    }

    private struct Output: Decodable {
        let isError: Bool
        let result: String?
        let structuredOutput: Content?
    }

    private struct Content: Decodable {
        let summary: String
        let findings: [PRReview.Finding]
    }

    private static let outputSchema = """
        {
          "type": "object",
          "properties": {
            "summary": { "type": "string" },
            "findings": {
              "type": "array",
              "items": {
                "type": "object",
                "properties": {
                  "level": { "type": "string", "enum": ["blocking", "shouldFix", "nit"] },
                  "category": { "type": "string", "enum": ["Bug", "Security", "Performance", "Design", "Tests", "Docs", "Style"] },
                  "title": { "type": "string" },
                  "path": { "type": "string" },
                  "line": { "type": "integer" },
                  "details": { "type": "string" },
                  "fix": { "type": "string" }
                },
                "required": ["level", "category", "title", "details", "fix"]
              }
            }
          },
          "required": ["summary", "findings"]
        }
        """
}
