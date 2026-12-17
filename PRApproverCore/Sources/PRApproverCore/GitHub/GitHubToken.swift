import Foundation

enum GitHubTokenError: LocalizedError {
    case ghNotFound
    case notLoggedIn(details: String)

    var errorDescription: String? {
        switch self {
        case .ghNotFound:
            String(localized: "Couldn’t find the gh CLI. Install it with `brew install gh`.", bundle: .module)
        case .notLoggedIn(let details):
            String(localized: "gh isn’t logged in. Run `gh auth login` in Terminal.\n\(details)", bundle: .module)
        }
    }
}

extension CommandLineTool {
    static func gh() throws -> CommandLineTool {
        guard let gh = locate("gh") else { throw GitHubTokenError.ghNotFound }
        return gh
    }
}

public enum GitHubToken {
    public static func load() async throws -> String {
        let result = try await CommandLineTool.gh().run(["auth", "token"])
        guard result.exitStatus == 0, !result.standardOutput.isEmpty else {
            throw GitHubTokenError.notLoggedIn(details: result.standardError)
        }
        return result.standardOutput
    }
}
