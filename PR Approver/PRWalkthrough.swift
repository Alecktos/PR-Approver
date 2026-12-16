import Foundation

/// Claude's guided route through a pull request's changes at one commit.
struct PRWalkthrough: Codable {
    let commit: String
    let date: Date
    let overview: String
    let stops: [Stop]

    struct Stop: Codable, Hashable {
        let title: String
        let role: Role
        let path: String
        let explanation: String
        let watchFor: String?
        let lines: [Line]

        var firstLineNumber: Int? {
            lines.lazy.compactMap(\.number).first
        }
    }

    enum Role: String, Codable {
        case entryPoint, coreLogic, data, userInterface, integration, tests, configuration
    }

    struct Line: Codable, Hashable {
        let kind: Kind
        let number: Int?
        let text: String
    }

    enum Kind: String, Codable {
        case added, removed, context
    }

    func isOutdated(for pr: PullRequest) -> Bool {
        commit != pr.headCommit
    }
}

enum ClaudeWalkthrough {
    static func make(_ pr: PullRequest) async throws -> PRWalkthrough {
        let content: Content = try await ClaudeCode.structuredOutput(
            prompt: ClaudePrompt.walkingThrough(pr.url, in: appLanguage), schema: outputSchema
        )
        return PRWalkthrough(commit: pr.headCommit, date: .now, overview: content.overview, stops: content.stops)
    }

    /// The language the app's UI is shown in, named in English for the prompt.
    private static var appLanguage: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        return Locale(identifier: "en").localizedString(forLanguageCode: code) ?? "English"
    }

    private struct Content: Decodable {
        let overview: String
        let stops: [PRWalkthrough.Stop]
    }

    private static let outputSchema = """
        {
          "type": "object",
          "properties": {
            "overview": { "type": "string" },
            "stops": {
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
          "required": ["overview", "stops"]
        }
        """
}
