import Foundation

enum GitHubTokenError: LocalizedError {
    case ghNotFound
    case notLoggedIn(details: String)

    var errorDescription: String? {
        switch self {
        case .ghNotFound:
            "Couldn’t find the gh CLI. Install it with `brew install gh`."
        case .notLoggedIn(let details):
            "gh isn’t logged in. Run `gh auth login` in Terminal.\n\(details)"
        }
    }
}

enum GitHubToken {
    // GUI apps don't inherit the shell's PATH, so gh has to be located explicitly.
    private static let ghCandidatePaths = [
        "/opt/homebrew/bin/gh",
        "/usr/local/bin/gh",
        "/run/current-system/sw/bin/gh",
        "/etc/profiles/per-user/\(NSUserName())/bin/gh",
        "\(NSHomeDirectory())/.nix-profile/bin/gh",
    ]

    static func load() async throws -> String {
        guard let gh = ghCandidatePaths.first(where: FileManager.default.isExecutableFile(atPath:)) else {
            throw GitHubTokenError.ghNotFound
        }
        let result = try await run(gh, arguments: ["auth", "token"])
        guard result.exitStatus == 0, !result.standardOutput.isEmpty else {
            throw GitHubTokenError.notLoggedIn(details: result.standardError)
        }
        return result.standardOutput
    }

    nonisolated private struct ProcessResult: Sendable {
        let exitStatus: Int32
        let standardOutput: String
        let standardError: String
    }

    @concurrent
    nonisolated private static func run(_ executable: String, arguments: [String]) async throws -> ProcessResult {
        let process = Process()
        process.executableURL = URL(filePath: executable)
        process.arguments = arguments
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        try process.run()
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        let error = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        return ProcessResult(
            exitStatus: process.terminationStatus,
            standardOutput: String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines),
            standardError: String(decoding: error, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }
}
