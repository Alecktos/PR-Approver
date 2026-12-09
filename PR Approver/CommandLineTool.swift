import Foundation

enum CommandLineToolError: LocalizedError {
    case failed(command: String, details: String)

    var errorDescription: String? {
        switch self {
        case .failed(let command, let details):
            "`\(command)` failed.\n\(details)"
        }
    }
}

nonisolated struct ProcessResult: Sendable {
    let exitStatus: Int32
    let standardOutput: String
    let standardError: String
}

nonisolated struct CommandLineTool: Sendable {
    let path: String

    // GUI apps don't inherit the shell's PATH, so tools have to be located explicitly.
    private static let searchDirectories = [
        "\(NSHomeDirectory())/.local/bin",
        "/opt/homebrew/bin",
        "/usr/local/bin",
        "/run/current-system/sw/bin",
        "/etc/profiles/per-user/\(NSUserName())/bin",
        "\(NSHomeDirectory())/.nix-profile/bin",
        "\(NSHomeDirectory())/.claude/local",
        "/usr/bin",
    ]

    static func locate(_ name: String) -> CommandLineTool? {
        searchDirectories
            .map { "\($0)/\(name)" }
            .first(where: FileManager.default.isExecutableFile(atPath:))
            .map(CommandLineTool.init)
    }

    private var name: String {
        URL(filePath: path).lastPathComponent
    }

    /// Runs the tool and returns its trimmed standard output, throwing when it exits with an error.
    @discardableResult
    func output(_ arguments: [String], in directory: URL? = nil) async throws -> String {
        let result = try await run(arguments, in: directory)
        guard result.exitStatus == 0 else {
            throw CommandLineToolError.failed(command: "\(name) \(arguments.first ?? "")", details: result.standardError)
        }
        return result.standardOutput
    }

    @concurrent
    func run(_ arguments: [String], in directory: URL? = nil) async throws -> ProcessResult {
        let process = Process()
        process.executableURL = URL(filePath: path)
        process.arguments = arguments
        process.currentDirectoryURL = directory
        process.environment = Self.environment
        process.standardInput = FileHandle.nullDevice
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        try process.run()
        async let error = Self.readToEnd(stderr)
        let output = await Self.readToEnd(stdout)
        let errorOutput = await error
        process.waitUntilExit()

        return ProcessResult(
            exitStatus: process.terminationStatus,
            standardOutput: String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines),
            standardError: String(decoding: errorOutput, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    /// Gives the tools the PATH they'd have in a terminal, and keeps git from waiting for a password nobody can type.
    private static var environment: [String: String] {
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = (searchDirectories + [environment["PATH"] ?? ""]).joined(separator: ":")
        environment["GIT_TERMINAL_PROMPT"] = "0"
        return environment
    }

    @concurrent
    private static func readToEnd(_ pipe: Pipe) async -> Data {
        pipe.fileHandleForReading.readDataToEndOfFile()
    }
}
