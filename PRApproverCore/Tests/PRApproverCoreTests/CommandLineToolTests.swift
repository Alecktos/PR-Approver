import Testing

@testable import PRApproverCore

struct CommandLineToolTests {
    @Test(.timeLimit(.minutes(1)))
    func noticesThatEveryToolExits() async throws {
        let shell = CommandLineTool(path: "/bin/sh")
        try await withThrowingTaskGroup { group in
            for number in 0..<20 {
                group.addTask {
                    for _ in 0..<20 {
                        let result = try await shell.run(["-c", "echo $GREETING; exit \(number)"], environment: ["GREETING": "hi"])
                        #expect(result.exitStatus == number)
                        #expect(result.standardOutput == "hi")
                    }
                }
            }
            try await group.waitForAll()
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func stopsAToolThatHangsAndWhatItStarted() async throws {
        let shell = CommandLineTool(path: "/bin/sh")
        let start = ContinuousClock.now
        await #expect(throws: CommandLineToolError.self) {
            try await shell.run(["-c", "trap '' TERM; (trap '' TERM; sleep 50; sleep 50) & wait"], timeLimit: .milliseconds(200))
        }
        #expect(ContinuousClock.now - start < .seconds(10))
    }

    @Test func letsAToolFinishWithinItsTimeLimit() async throws {
        let result = try await CommandLineTool(path: "/bin/echo").run(["hi"], timeLimit: .seconds(30))
        #expect(result.standardOutput == "hi")
    }

    @Test func handsOverLinesAsTheyAreWritten() async throws {
        let (lines, written) = AsyncStream.makeStream(of: String.self)
        let script = "printf 'å 1\\n\\n2'; sleep 0.1; printf ' b\\nlast'"
        let result = try await CommandLineTool(path: "/bin/sh").run(["-c", script]) { written.yield($0) }
        written.finish()
        var received: [String] = []
        for await line in lines { received.append(line) }
        #expect(received == ["å 1", "", "2 b", "last"])
        #expect(result.standardOutput == "å 1\n\n2 b\nlast")
    }
}
