import Foundation
import Testing

@testable import PRApproverCore

/// Pushes fixes to made-up repositories in a temporary folder.
struct FixWorkspaceTests {
    let repositories = TestRepositories()

    @Test func pushesExactlyTheStagedChangesToThePRsBranch() async throws {
        defer { repositories.remove() }
        let workspace = try await openWorkspace()
        let head = workspace.checkout.commit
        let code = workspace.checkout.code
        try "fixed\n".write(to: code.appending(path: "a.txt"), atomically: true, encoding: .utf8)
        try "new\n".write(to: code.appending(path: "å b.txt"), atomically: true, encoding: .utf8)

        let files = try await workspace.stageChanges()
        #expect(files.map(\.path) == ["a.txt", "å b.txt"])
        #expect(files.map(\.status) == [.modified, .added])
        #expect(files.first?.lines?.map(\.diffText) == [" @@ -1 +1 @@", "-changed", "+fixed"])

        try "changed after the diff was shown\n".write(to: code.appending(path: "a.txt"), atomically: true, encoding: .utf8)
        let page = try await workspace.push(message: "Fix it\n\n# Not a comment")

        let pushed = try await repositories.git(repositories.origin, "rev-parse", "feature")
        #expect(page.absoluteString == "https://github.com/example/app/pull/7/commits/\(pushed)")
        #expect(try await repositories.git(repositories.origin, "rev-parse", "feature^") == head)
        #expect(try await repositories.git(repositories.origin, "show", "feature:a.txt") == "fixed")
        #expect(try await repositories.git(repositories.origin, "log", "-1", "--format=%B", "feature") == "Fix it\n\n# Not a comment")

        workspace.close()
        #expect(await PRCheckout.removeFinished(in: repositories.checkouts) == 1)
        #expect(!FileManager.default.fileExists(atPath: workspace.checkout.folder.path()))
    }

    @Test func leavesABranchWithNewCommitsAlone() async throws {
        defer { repositories.remove() }
        let workspace = try await openWorkspace()
        try "fixed\n".write(to: workspace.checkout.code.appending(path: "a.txt"), atomically: true, encoding: .utf8)
        _ = try await workspace.stageChanges()
        let newer = try await repositories.commitToPR("someone else's\n")

        for _ in 1...2 {
            await #expect(throws: FixError.newCommits) { try await workspace.push(message: "Fix it") }
        }
        #expect(try await repositories.git(repositories.origin, "rev-parse", "feature") == newer)
        workspace.close()
    }

    @Test func showsNoFilesWhenNothingChanged() async throws {
        defer { repositories.remove() }
        let workspace = try await openWorkspace()
        #expect(try await workspace.stageChanges().isEmpty)
        workspace.close()
    }

    @Test func needsABranchToPushTo() async throws {
        await #expect(throws: FixError.branchDeleted) { try await FixWorkspace.open(for: .example(headRepository: nil)) }
    }

    private func openWorkspace() async throws -> FixWorkspace {
        try await repositories.makeOriginAndClone()
        try await repositories.git(repositories.origin, "checkout", "--quiet", "main")
        try await repositories.git(repositories.clone, "config", "user.name", "Test")
        try await repositories.git(repositories.clone, "config", "user.email", "test@example.com")
        try await repositories.git(repositories.clone, "config", "commit.gpgsign", "false")
        let repository = try #require(await LocalRepository.find(for: .example(), in: [repositories.root]))
        let checkout = try await PRCheckout.make(of: .example(), from: repository, in: repositories.checkout)
        return await FixWorkspace(pr: .example(), checkout: checkout, repository: repository)
    }
}
