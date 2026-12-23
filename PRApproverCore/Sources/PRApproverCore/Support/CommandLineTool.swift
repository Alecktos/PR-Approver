import Foundation

enum CommandLineToolError: LocalizedError {
    case timedOut(tool: String)

    var errorDescription: String? {
        switch self {
        case .timedOut(let tool):
            String(localized: "\(tool) took too long to answer. Check your network connection and try again.", bundle: .module)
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

    /// Runs the tool to its end. `onLine` gets each line of its output as soon as it's written.
    @concurrent
    func run(
        _ arguments: [String], in directory: URL? = nil, environment: [String: String] = [:], timeLimit: Duration? = nil,
        onLine: (@Sendable (String) -> Void)? = nil
    ) async throws -> ProcessResult {
        #if DEBUG
            if DemoData.isOn { throw DemoError.toolsAreOff }
        #endif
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
        let id = process.processIdentifier
        let timeout = timeLimit.map { limit in Task { await Self.stop(id, after: limit) } }
        defer { timeout?.cancel() }
        async let error = Self.readToEnd(stderr)
        let output = if let onLine { await Self.readLines(stdout, onLine) } else { await Self.readToEnd(stdout) }
        let errorOutput = await error
        guard let exitStatus = await exitStatuses.first(where: { _ in true }) else { throw CancellationError() }
        timeout?.cancel()
        if await timeout?.value == true {
            throw CommandLineToolError.timedOut(tool: URL(filePath: path).lastPathComponent)
        }

        return ProcessResult(
            exitStatus: exitStatus,
            standardOutput: String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines),
            standardError: String(decoding: errorOutput, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    /// Stops the process unless the task is cancelled before the time is up, and
    /// returns whether it did. The processes it started are stopped too: one
    /// that hangs would keep the output open, and so keep `run` waiting for it.
    private static func stop(_ process: pid_t, after limit: Duration) async -> Bool {
        do { try await Task.sleep(for: limit) } catch { return false }
        let processes = descendants(of: process) + [process]
        for id in processes { kill(id, SIGTERM) }
        try? await Task.sleep(for: .seconds(1))
        for id in processes { kill(id, SIGKILL) }
        return true
    }

    private static func descendants(of process: pid_t) -> [pid_t] {
        var children = [pid_t](repeating: 0, count: 256)
        let count = proc_listchildpids(process, &children, Int32(children.count * MemoryLayout<pid_t>.stride))
        return children.prefix(max(0, Int(count))).flatMap { descendants(of: $0) + [$0] }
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

    @concurrent
    private static func readLines(_ pipe: Pipe, _ onLine: (String) -> Void) async -> Data {
        let newline = UInt8(ascii: "\n")
        var output = Data()
        var unfinished = Data()
        while case let chunk = pipe.fileHandleForReading.availableData, !chunk.isEmpty {
            output += chunk
            var lines = chunk.split(separator: newline, omittingEmptySubsequences: false)
            let last = lines.removeLast()
            for line in lines {
                onLine(String(decoding: unfinished + line, as: UTF8.self))
                unfinished = Data()
            }
            unfinished += last
        }
        if !unfinished.isEmpty { onLine(String(decoding: unfinished, as: UTF8.self)) }
        return output
    }
}
