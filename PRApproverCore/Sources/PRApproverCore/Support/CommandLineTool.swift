import Foundation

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

    @concurrent
    func run(_ arguments: [String], in directory: URL? = nil, environment: [String: String] = [:]) async throws -> ProcessResult {
        let process = Process()
        process.executableURL = URL(filePath: path)
        process.arguments = arguments
        process.currentDirectoryURL = directory
        process.environment = Self.environment.merging(environment) { $1 }
        process.standardInput = FileHandle.nullDevice
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        // waitUntilExit can wait forever when it's called on another thread than
        // run, which happens when the task resumes after an await.
        let (exitStatuses, exit) = AsyncStream.makeStream(of: Int32.self)
        process.terminationHandler = {
            exit.yield($0.terminationStatus)
            exit.finish()
        }

        try process.run()
        async let error = Self.readToEnd(stderr)
        let output = await Self.readToEnd(stdout)
        let errorOutput = await error
        guard let exitStatus = await exitStatuses.first(where: { _ in true }) else { throw CancellationError() }

        return ProcessResult(
            exitStatus: exitStatus,
            standardOutput: String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines),
            standardError: String(decoding: errorOutput, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    /// Gives the tools the PATH they'd have in a terminal, so that Claude can run gh.
    private static var environment: [String: String] {
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = (searchDirectories + [environment["PATH"] ?? ""]).joined(separator: ":")
        return environment
    }

    @concurrent
    private static func readToEnd(_ pipe: Pipe) async -> Data {
        pipe.fileHandleForReading.readDataToEndOfFile()
    }
}
