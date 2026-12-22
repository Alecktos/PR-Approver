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
}
