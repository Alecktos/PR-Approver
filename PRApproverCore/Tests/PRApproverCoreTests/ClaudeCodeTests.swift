import Foundation
import Testing

@testable import PRApproverCore

struct ClaudeCodeTests {
    @Test func putsThePromptLastAfterTheCallersOptions() {
        let commandLine = ClaudeCode.commandLine(["--resume", "abc"], access: .readGitHub, prompt: "Hi")
        #expect(commandLine.suffix(3) == ["--resume", "abc", "Hi"])
    }

    @Test func letsClaudeOnlyReadFromGitHub() throws {
        let commandLine = ClaudeCode.commandLine([], access: .readGitHub, prompt: "Hi")
        let allowedStart = try #require(commandLine.firstIndex(of: "--allowedTools"))
        let allowedEnd = try #require(commandLine.firstIndex(of: "--disallowedTools"))
        let allowed = commandLine[(allowedStart + 1)..<allowedEnd]
        #expect(!allowed.isEmpty)
        #expect(allowed.allSatisfy { $0.hasPrefix("Bash(gh ") })
        #expect(allowed.filter { $0.hasPrefix("Bash(gh api") }.allSatisfy { $0.hasPrefix("Bash(gh api --method GET ") })
    }

    @Test func givesNoToolsForTextInThePrompt() {
        let commandLine = ClaudeCode.commandLine([], access: .noTools, prompt: "Translate")
        #expect(commandLine.contains("--tools"))
        #expect(commandLine[commandLine.firstIndex(of: "--tools")! + 1] == "")
        #expect(!commandLine.contains("--allowedTools"))
    }

    @Test func startsOrResumesASession() {
        let id = UUID()
        #expect(ClaudeCode.Session(id: id, isNew: true).arguments == ["--session-id", id.uuidString.lowercased()])
        #expect(ClaudeCode.Session(id: id, isNew: false).arguments == ["--resume", id.uuidString.lowercased()])
    }
}
