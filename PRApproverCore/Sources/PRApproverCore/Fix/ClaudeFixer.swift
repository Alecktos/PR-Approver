import Foundation

/// Fixes the findings of a review with Claude Code.
public enum ClaudeFixer {
    /// Edits the code in the workspace, for the user to look at before it's pushed.
    public static func fix(
        _ finding: PRReview.Finding, reviewedAt commit: String, in workspace: FixWorkspace, language: ContentLanguage,
        onActivity: @escaping ClaudeActivity.Handler
    ) async throws -> PRFix {
        let prompt = ClaudePrompt.fixing(
            finding, reviewedAt: commit, of: workspace.pr.url, in: language, checkout: workspace.checkout,
            recentCommits: try await workspace.recentCommits()
        )
        let content: Content = try await ClaudeCode.structuredOutput(
            prompt: prompt, schema: outputSchema, access: .editCheckout(workspace.checkout), onActivity: onActivity
        )
        return PRFix(summary: content.summary, commitMessage: content.commitMessage, files: try await workspace.stageChanges())
    }

    private struct Content: Decodable {
        let summary: String
        let commitMessage: String
    }

    private static let outputSchema = """
        {
          "type": "object",
          "properties": {
            "summary": { "type": "string" },
            "commitMessage": { "type": "string" }
          },
          "required": ["summary", "commitMessage"]
        }
        """
}
