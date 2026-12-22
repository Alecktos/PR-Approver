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

    @Test func letsClaudeReadOnlyTheCheckoutBesidesGitHub() {
        let checkout = PRCheckout(commit: "abc123", folder: URL(filePath: "/checkouts/1"))
        let local = ClaudeCode.commandLine([], access: .readCode(in: checkout), prompt: "Hi")
        let remote = ClaudeCode.commandLine([], access: .readCode(in: nil), prompt: "Hi")
        #expect(local[local.firstIndex(of: "--add-dir")! + 1] == "/checkouts/1")
        #expect(local[local.firstIndex(of: "--tools")! + 1] == "Bash,Read,Grep,Glob")
        #expect(remote[remote.firstIndex(of: "--tools")! + 1] == "Bash")
        #expect(!remote.contains("--add-dir"))
        #expect(
            local.suffix(from: local.firstIndex(of: "--allowedTools")!) == remote.suffix(from: remote.firstIndex(of: "--allowedTools")!))
    }

    @Test func letsClaudeEditTheCheckoutButNotItsGitFiles() throws {
        let checkout = PRCheckout(commit: "abc123", folder: URL(filePath: "/checkouts/1"))
        let commandLine = ClaudeCode.commandLine([], access: .editCheckout(checkout), prompt: "Hi")
        let deniedStart = try #require(commandLine.firstIndex(of: "--disallowedTools"))
        #expect(commandLine[..<deniedStart].contains("Edit(//checkouts/1/code/**)"))
        #expect(commandLine[deniedStart...].contains("Edit(//checkouts/1/code/.git)"))
        #expect(commandLine[deniedStart...].contains("Edit(//checkouts/1/code/**/.git/**)"))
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
