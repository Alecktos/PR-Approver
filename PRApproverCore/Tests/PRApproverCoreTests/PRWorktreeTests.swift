import Foundation
import Testing

@testable import PRApproverCore

/// Runs git on made-up repositories in a temporary folder.
struct PRWorktreeTests {
    let repositories = TestRepositories()
    var worktrees: URL { repositories.folder.appending(path: "worktrees") }

    @Test func checksOutThePRWithoutTouchingTheClone() async throws {
        defer { repositories.remove() }
        try await repositories.makeOriginAndClone()
        let refsBefore = try await repositories.git(repositories.clone, "for-each-ref")

        let worktree = try await make()

        #expect(worktree.folder.path().hasSuffix("worktrees/example/app-7"))
        #expect(try text(in: worktree) == "changed\n")
        #expect(try await repositories.git(repositories.clone, "for-each-ref") == refsBefore)
        #expect(try await repositories.git(repositories.clone, "status", "--porcelain").isEmpty)
    }

    @Test func needsACloneOfTheRepository() async throws {
        await #expect(throws: PRWorktreeError.self) {
            try await PRWorktree.make(for: .example(), clonesIn: [], root: worktrees)
        }
    }

    @Test func movesToNewCommitsAlsoWhenIntelliJHasWrittenItsSettings() async throws {
        defer { repositories.remove() }
        try await repositories.makeOriginAndClone()
        _ = try await make()
        var worktree = try #require(PRWorktree.existing(for: .example(), root: worktrees))
        try write("<project/>", to: ".idea/misc.xml", in: worktree)
        let newest = try await repositories.commitToPR("newest\n")

        try await worktree.update(to: .example(headCommit: newest))

        #expect(worktree.commit == newest)
        #expect(try text(in: worktree) == "newest\n")
    }

    @Test func leavesTheUsersChangesAlone() async throws {
        defer { repositories.remove() }
        try await repositories.makeOriginAndClone()
        var worktree = try await make()
        try write("mine\n", to: "a.txt", in: worktree)
        let newest = try await repositories.commitToPR("newest\n")

        try await worktree.update(to: .example(headCommit: newest))

        #expect(try text(in: worktree) == "mine\n")
        #expect(try await !remove(worktree, headOnGitHub: newest))
        #expect(worktree.exists)
    }

    @Test func leavesNewFilesAlone() async throws {
        defer { repositories.remove() }
        try await repositories.makeOriginAndClone()
        let worktree = try await make()
        try write("mine\n", to: "notes/new.txt", in: worktree)
        #expect(try await !remove(worktree, headOnGitHub: worktree.commit))
    }

    @Test func leavesCommitsAloneUntilTheyAreInThePR() async throws {
        defer { repositories.remove() }
        try await repositories.makeOriginAndClone()
        var worktree = try await make()
        let checkedOut = worktree.commit
        try write("mine\n", to: "a.txt", in: worktree)
        try await repositories.git(
            worktree.folder, "-c", "user.name=Test", "-c", "user.email=test@example.com", "-c", "commit.gpgsign=false",
            "commit", "--quiet", "--all", "--message", "Mine"
        )
        let mine = try await repositories.git(worktree.folder, "rev-parse", "HEAD")
        let newest = try await repositories.commitToPR("newest\n")

        try await worktree.update(to: .example(headCommit: newest))

        #expect(try text(in: worktree) == "mine\n")
        #expect(try await !remove(worktree, headOnGitHub: checkedOut))
        #expect(try await remove(worktree, headOnGitHub: mine))
    }

    @Test func leavesTheUsersBranchCheckedOut() async throws {
        defer { repositories.remove() }
        try await repositories.makeOriginAndClone()
        var worktree = try await make()
        try await repositories.git(worktree.folder, "switch", "--quiet", "--create", "mine")
        let newest = try await repositories.commitToPR("newest\n")

        try await worktree.update(to: .example(headCommit: newest))

        #expect(try await repositories.git(worktree.folder, "branch", "--show-current") == "mine")
        #expect(try text(in: worktree) == "changed\n")
    }

    @Test func canBeMadeAgainAfterItIsRemovedOrDeleted() async throws {
        defer { repositories.remove() }
        try await repositories.makeOriginAndClone()
        let first = try await make()
        #expect(try await remove(first, headOnGitHub: "other"))
        #expect(!first.exists)
        #expect(try await repositories.git(repositories.clone, "worktree", "list").split(separator: "\n").count == 1)

        let second = try await make()
        try FileManager.default.removeItem(at: second.folder)
        #expect(try await make().exists)
    }

    @Test func findsOnlyWorktreesWithTheAppsMark() async throws {
        defer { repositories.remove() }
        try await repositories.makeOriginAndClone()
        let worktree = try await make()
        let unmarked = worktrees.appending(path: "example/other-1")
        try await repositories.git(repositories.clone, "worktree", "add", "--quiet", "--detach", unmarked.path())

        #expect(PRWorktree.all(in: worktrees).map(\.folder.lastPathComponent) == ["app-7"])
        #expect(try await repositories.git(worktree.folder, "status", "--porcelain").isEmpty)
        #expect(try await remove(worktree, headOnGitHub: worktree.commit))
        #expect(PRWorktree.all(in: worktrees).isEmpty)
        #expect(FileManager.default.fileExists(atPath: unmarked.path()))
    }

    @Test func mayBeOpenForAWeekWhileIntelliJRuns() async throws {
        defer { repositories.remove() }
        try await repositories.makeOriginAndClone()
        var worktree = try await make()
        let day = TimeInterval(24 * 60 * 60)
        let opened = Date(timeIntervalSince1970: 1_000_000)
        try worktree.markAsOpened(at: opened)

        let found = try #require(PRWorktree.existing(for: .example(), root: worktrees))
        #expect(found.lastOpened == opened)
        #expect(found.mayBeOpen(whileIntelliJRuns: true, now: opened + 6 * day))
        #expect(!found.mayBeOpen(whileIntelliJRuns: true, now: opened + 7 * day))
        #expect(!found.mayBeOpen(whileIntelliJRuns: false, now: opened + day))
    }

    @Test func marksTheWorktreesOfVersionsWithoutMarks() async throws {
        defer { repositories.remove() }
        try await repositories.makeOriginAndClone()
        let worktree = try await make()
        let metadata = try await repositories.git(worktree.folder, "rev-parse", "--absolute-git-dir")
        try FileManager.default.removeItem(at: URL(filePath: metadata).appending(path: "pr-approver.json"))
        #expect(PRWorktree.all(in: worktrees).isEmpty)

        struct Archived: Encodable {
            let folder: URL
            let repository: LocalRepository
            let commit: String
        }
        let archive = repositories.folder.appending(path: "worktrees.json")
        let archived = Archived(folder: worktree.folder, repository: worktree.repository, commit: worktree.commit)
        let deleted = Archived(
            folder: worktrees.appending(path: "example/app-8"), repository: worktree.repository, commit: worktree.commit)
        try JSONEncoder().encode(["PR_1": archived, "PR_2": deleted]).write(to: archive)
        try PRWorktree.markArchived(in: archive)

        #expect(PRWorktree.existing(for: .example(), root: worktrees)?.commit == worktree.commit)
        #expect(!FileManager.default.fileExists(atPath: archive.path()))
    }

    private func make() async throws -> PRWorktree {
        try await PRWorktree.make(for: .example(), clonesIn: [repositories.root], root: worktrees)
    }

    private func remove(_ worktree: PRWorktree, headOnGitHub: String) async throws -> Bool {
        try await worktree.remove(headOnGitHub: headOnGitHub) { try FileManager.default.removeItem(at: $0) }
    }

    private func text(in worktree: PRWorktree) throws -> String {
        try String(contentsOf: worktree.folder.appending(path: "a.txt"), encoding: .utf8)
    }

    private func write(_ text: String, to path: String, in worktree: PRWorktree) throws {
        let file = worktree.folder.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }
}
