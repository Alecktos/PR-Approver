import Foundation

enum ClaudeReviewError: LocalizedError {
    case claudeNotFound
    case skillNotInstalled
    case failed(details: String)

    var errorDescription: String? {
        switch self {
        case .claudeNotFound:
            "Couldn’t find Claude Code. Install it from https://claude.com/claude-code."
        case .skillNotInstalled:
            "The \(ClaudeReviewer.skill) skill isn’t installed. See the PR Approver README for how to install it."
        case .failed(let details):
            "Claude couldn’t review the PR.\n\(details)"
        }
    }
}

/// Reviews pull requests with Claude Code's pr-approver-review skill.
enum ClaudeReviewer {
    static let skill = "pr-approver-review"

    static func review(_ pr: PullRequest) async throws -> PRReview {
        guard let claude = CommandLineTool.locate("claude") else { throw ClaudeReviewError.claudeNotFound }
        guard FileManager.default.fileExists(atPath: skillFile.path) else { throw ClaudeReviewError.skillNotInstalled }
        let folder = try await ReviewFolder.prepare(for: pr)
        let result = try await claude.run(arguments(reviewing: pr, in: folder), in: folder.url)

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let output = try? decoder.decode(Output.self, from: Data(result.standardOutput.utf8)) else {
            throw ClaudeReviewError.failed(details: [result.standardError, result.standardOutput].first { !$0.isEmpty } ?? "")
        }
        guard !output.isError, let review = output.structuredOutput else {
            throw ClaudeReviewError.failed(details: output.result ?? "")
        }
        return PRReview(commit: folder.commit, date: .now, summary: review.summary, findings: review.findings)
    }

    // Without the skill, Claude would take the command for a plain request and
    // review the PR without the rules and output format the app relies on.
    private static var skillFile: URL {
        let configFolder = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"].map { URL(filePath: $0) }
            ?? .homeDirectory.appending(path: ".claude")
        return configFolder.appending(path: "skills/\(skill)/SKILL.md")
    }

    /// The PR's text and code come from other people and may try to instruct
    /// Claude, so it gets only tools that read the review folder, and none that
    /// run commands, reach the network or change anything. User settings stay on
    /// because Claude Code finds the user's skills through them.
    private static func arguments(reviewing pr: PullRequest, in folder: ReviewFolder) -> [String] {
        [
            "--print",
            "--setting-sources", "user",
            "--strict-mcp-config",
            "--no-session-persistence",
            "--permission-mode", "dontAsk",
            "--tools", "Read,Grep,Glob",
            "--allowedTools", "Read,Grep,Glob",
            "--output-format", "json",
            "--json-schema", outputSchema,
            "/\(skill) \(pr.url.absoluteString) \(folder.url.path)",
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
