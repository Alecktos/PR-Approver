import Foundation
import Testing

@testable import PRApproverCore

/// Runs git on made-up repositories in a temporary folder.
struct PRCheckoutTests {
    let folder = URL.temporaryDirectory.appending(path: "PRCheckoutTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    var origin: URL { folder.appending(path: "origin") }
    var root: URL { folder.appending(path: "code") }
    var clone: URL { root.appending(path: "github.com/example/app") }
    var checkout: URL { folder.appending(path: "checkouts/1") }

    @Test func checksOutTheNewestCommitOnTheRemote() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try await makeOriginAndClone()
        let refsBefore = try await git(clone, "for-each-ref")
        let newest = try await commitToPR("newest\n")

        let repository = try #require(await LocalRepository.find(for: .example(), in: [root]))
        #expect(repository.remote == "upstream")
        let made = try await PRCheckout.make(of: .example(headCommit: "older"), from: repository, in: checkout)

        #expect(made.commit == newest)
        #expect(try String(contentsOf: made.code.appending(path: "a.txt"), encoding: .utf8) == "newest\n")
        let diff = try String(contentsOf: made.diff, encoding: .utf8)
        #expect(diff.contains("-first\n+newest"))
        #expect(!diff.contains("only-on-main.txt"))
        #expect(try await git(clone, "for-each-ref") == refsBefore)
        #expect(try await git(clone, "status", "--porcelain").isEmpty)

        await PRCheckout.remove(checkout)
        #expect(!exists(checkout))
        #expect(try await git(clone, "worktree", "list").split(separator: "\n").count == 1)
    }

    @Test func runsNeitherHooksNorFilters() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try await makeOriginAndClone()
        let trace = folder.appending(path: "trace")
        let hook = clone.appending(path: ".git/hooks/post-checkout")
        try "#!/bin/sh\ntouch '\(trace.path())'\n".write(to: hook, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook.path())
        try await git(clone, "config", "filter.trace.smudge", "touch '\(trace.path())'; cat")
        try await git(clone, "config", "filter.trace.required", "true")
        try "*.txt filter=trace\n".write(to: clone.appending(path: ".git/info/attributes"), atomically: true, encoding: .utf8)

        let repository = try #require(await LocalRepository.find(for: .example(), in: [root]))
        let made = try await PRCheckout.make(of: .example(), from: repository, in: checkout)

        #expect(exists(made.code.appending(path: "a.txt")))
        #expect(!exists(trace))
        await PRCheckout.remove(checkout)
    }

    @Test func removesOnlyCheckoutsWhoseAppHasQuit() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let pidNoProcessCanHave = Int32.max
        let abandoned = folder.appending(path: "\(pidNoProcessCanHave)-a")
        let inUse = folder.appending(path: "\(getpid())-b")
        for checkout in [abandoned, inUse] {
            try FileManager.default.createDirectory(at: checkout, withIntermediateDirectories: true)
        }
        await PRCheckout.removeLeftovers(in: folder)
        #expect(!exists(abandoned))
        #expect(exists(inUse))
    }

    @Test func findsNothingWithoutAMatchingClone() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: clone, withIntermediateDirectories: true)
        try await git(clone, "init", "--quiet")
        try await git(clone, "remote", "add", "origin", "git@github.com:example/other.git")
        #expect(await LocalRepository.find(for: .example(), in: [root]) == nil)
        #expect(await LocalRepository.find(for: .example(), in: []) == nil)
    }

    /// The clone's remote has the PR's GitHub address, which git swaps for the origin's folder.
    private func makeOriginAndClone() async throws {
        try FileManager.default.createDirectory(at: origin, withIntermediateDirectories: true)
        try await git(origin, "init", "--quiet", "--initial-branch=main")
        try await commit("first\n", to: "a.txt")
        try await git(origin, "clone", "--quiet", "--origin", "upstream", origin.path(), clone.path())
        try await git(clone, "remote", "set-url", "upstream", "https://github.com/example/app.git")
        try await git(clone, "config", "url.\(origin.path()).insteadOf", "https://github.com/example/app.git")
        try await git(origin, "checkout", "--quiet", "-b", "feature")
        try await commitToPR("changed\n")
        try await git(origin, "checkout", "--quiet", "main")
        try await commit("main\n", to: "only-on-main.txt")
        try await git(origin, "checkout", "--quiet", "feature")
    }

    @discardableResult
    private func commitToPR(_ text: String) async throws -> String {
        try await commit(text, to: "a.txt")
        try await git(origin, "update-ref", "refs/pull/7/head", "HEAD")
        return try await git(origin, "rev-parse", "HEAD")
    }

    private func commit(_ text: String, to file: String) async throws {
        try text.write(to: origin.appending(path: file), atomically: true, encoding: .utf8)
        try await git(origin, "add", ".")
        try await git(
            origin, "-c", "user.name=Test", "-c", "user.email=test@example.com", "-c", "commit.gpgsign=false",
            "commit", "--quiet", "--message", "Change \(file)"
        )
    }

    @discardableResult
    private func git(_ folder: URL, _ arguments: String...) async throws -> String {
        try await Git(folder: folder).run(arguments)
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }
}
