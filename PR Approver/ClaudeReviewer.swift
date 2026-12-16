import Foundation

/// Reviews pull requests with Claude Code.
enum ClaudeReviewer {
    static func review(_ pr: PullRequest) async throws -> PRReview {
        let review: Content = try await ClaudeCode.structuredOutput(prompt: ClaudePrompt.reviewing(pr.url), schema: outputSchema)
        return PRReview(commit: pr.headCommit, date: .now, summary: review.summary, findings: review.findings)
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
