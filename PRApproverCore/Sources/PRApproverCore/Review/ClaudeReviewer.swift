import Foundation

/// Reviews pull requests with Claude Code.
public enum ClaudeReviewer {
    public static func review(_ pr: PullRequest, in language: ContentLanguage, onActivity: @escaping ClaudeActivity.Handler) async throws
        -> PRReview
    {
        try await PRCheckout.using(pr) { checkout in
            let review: Content = try await ClaudeCode.structuredOutput(
                prompt: ClaudePrompt.reviewing(pr.url, in: language, checkout: checkout), schema: outputSchema,
                access: .readCode(in: checkout), onActivity: onActivity
            )
            return PRReview(
                commit: checkout?.commit ?? pr.headCommit, date: .now, language: language, summary: review.summary,
                findings: review.findings
            )
        }
    }

    public static func translate(_ review: PRReview, to language: ContentLanguage, onActivity: @escaping ClaudeActivity.Handler)
        async throws -> PRReview.Wording
    {
        try await ClaudeTranslator.translate(
            review.wording, from: review.language, to: language, schema: wordingSchema, onActivity: onActivity)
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

    private static let wordingSchema = """
        {
          "type": "object",
          "properties": {
            "summary": { "type": "string" },
            "findings": {
              "type": "array",
              "items": {
                "type": "object",
                "properties": {
                  "title": { "type": "string" },
                  "details": { "type": "string" },
                  "fix": { "type": "string" }
                },
                "required": ["title", "details", "fix"]
              }
            }
          },
          "required": ["summary", "findings"]
        }
        """
}
