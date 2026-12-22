import Foundation

/// Translates the text Claude wrote for a review or walkthrough, so that
/// switching language keeps the same findings or flows.
enum ClaudeTranslator {
    static func translate<Wording: Codable>(
        _ wording: Wording, from source: ContentLanguage, to target: ContentLanguage, schema: String,
        onActivity: @escaping ClaudeActivity.Handler
    ) async throws -> Wording {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        let json = String(decoding: try encoder.encode(wording), as: UTF8.self)
        return try await ClaudeCode.structuredOutput(
            prompt: ClaudePrompt.translating(json, from: source, to: target), schema: schema, access: .noTools,
            onActivity: onActivity
        )
    }
}
