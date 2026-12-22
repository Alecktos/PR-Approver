import Foundation

/// Makes walkthroughs of pull requests with Claude Code.
public enum ClaudeWalkthrough {
    public static func make(_ pr: PullRequest, in language: ContentLanguage, onActivity: @escaping ClaudeActivity.Handler) async throws
        -> PRWalkthrough
    {
        try await PRCheckout.using(pr) { checkout in
            let content: Content = try await ClaudeCode.structuredOutput(
                prompt: ClaudePrompt.walkingThrough(pr.url, in: language, checkout: checkout), schema: outputSchema,
                access: .readCode(in: checkout), onActivity: onActivity
            )
            return PRWalkthrough(
                commit: checkout?.commit ?? pr.headCommit, date: .now, language: language, overview: content.overview,
                flows: content.flows
            )
        }
    }

    public static func translate(_ walkthrough: PRWalkthrough, to language: ContentLanguage, onActivity: @escaping ClaudeActivity.Handler)
        async throws -> PRWalkthrough.Wording
    {
        try await ClaudeTranslator.translate(
            walkthrough.wording, from: walkthrough.language, to: language, schema: wordingSchema, onActivity: onActivity)
    }

    private struct Content: Decodable {
        let overview: String
        let flows: [PRWalkthrough.Flow]
    }

    private static let outputSchema = """
        {
          "type": "object",
          "properties": {
            "overview": { "type": "string" },
            "flows": {
              "type": "array",
              "items": {
                "type": "object",
                "properties": {
                  "title": { "type": "string" },
                  "story": { "type": "string" },
                  "steps": {
                    "type": "array",
                    "items": {
                      "type": "object",
                      "properties": {
                        "title": { "type": "string" },
                        "role": {
                          "type": "string",
                          "enum": ["entryPoint", "coreLogic", "data", "userInterface", "integration", "tests", "configuration"]
                        },
                        "path": { "type": "string" },
                        "explanation": { "type": "string" },
                        "watchFor": { "type": "string" },
                        "lines": {
                          "type": "array",
                          "items": {
                            "type": "object",
                            "properties": {
                              "kind": { "type": "string", "enum": ["added", "removed", "context"] },
                              "number": { "type": "integer" },
                              "text": { "type": "string" }
                            },
                            "required": ["kind", "text"]
                          }
                        }
                      },
                      "required": ["title", "role", "path", "explanation", "lines"]
                    }
                  }
                },
                "required": ["title", "story", "steps"]
              }
            }
          },
          "required": ["overview", "flows"]
        }
        """

    private static let wordingSchema = """
        {
          "type": "object",
          "properties": {
            "overview": { "type": "string" },
            "flows": {
              "type": "array",
              "items": {
                "type": "object",
                "properties": {
                  "title": { "type": "string" },
                  "story": { "type": "string" },
                  "steps": {
                    "type": "array",
                    "items": {
                      "type": "object",
                      "properties": {
                        "title": { "type": "string" },
                        "explanation": { "type": "string" },
                        "watchFor": { "type": "string" }
                      },
                      "required": ["title", "explanation"]
                    }
                  }
                },
                "required": ["title", "story", "steps"]
              }
            }
          },
          "required": ["overview", "flows"]
        }
        """
}
