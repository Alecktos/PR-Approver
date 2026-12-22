import Foundation
import Testing

@testable import PRApproverCore

/// Runs git on made-up repositories in a temporary folder.
struct PRCheckoutTests {
    let repositories = TestRepositories()
    var folder: URL { repositories.folder }
    var root: URL { repositories.root }
    var clone: URL { repositories.clone }
    var checkout: URL { repositories.checkout }

    @Test func checksOutTheNewestCommitOnTheRemote() async throws {
        defer { repositories.remove() }
        try await repositories.makeOriginAndClone()
        let refsBefore = try await repositories.git(clone, "for-each-ref")
        let newest = try await repositories.commitToPR("newest\n")

        let repository = try #require(await LocalRepository.find(for: .example(), in: [root]))
        #expect(repository.remote == "upstream")
        let made = try await PRCheckout.make(of: .example(headCommit: "older"), from: repository, in: checkout)

        #expect(made.commit == newest)
        #expect(try String(contentsOf: made.code.appending(path: "a.txt"), encoding: .utf8) == "newest\n")
        let diff = try String(contentsOf: made.diff, encoding: .utf8)
        #expect(diff.contains("-first\n+newest"))
        #expect(!diff.contains("only-on-main.txt"))
        #expect(try await repositories.git(clone, "for-each-ref") == refsBefore)
        #expect(try await repositories.git(clone, "status", "--porcelain").isEmpty)

        await PRCheckout.remove(checkout)
        #expect(!exists(checkout))
        #expect(try await repositories.git(clone, "worktree", "list").split(separator: "\n").count == 1)
    }

    @Test func runsNeitherHooksNorFilters() async throws {
        defer { repositories.remove() }
        try await repositories.makeOriginAndClone()
        let trace = folder.appending(path: "trace")
        let hook = clone.appending(path: ".git/hooks/post-checkout")
        try "#!/bin/sh\ntouch '\(trace.path())'\n".write(to: hook, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook.path())
        try await repositories.git(clone, "config", "filter.trace.smudge", "touch '\(trace.path())'; cat")
        try await repositories.git(clone, "config", "filter.trace.required", "true")
        try "*.txt filter=trace\n".write(to: clone.appending(path: ".git/info/attributes"), atomically: true, encoding: .utf8)

        let repository = try #require(await LocalRepository.find(for: .example(), in: [root]))
        let made = try await PRCheckout.make(of: .example(), from: repository, in: checkout)

        #expect(exists(made.code.appending(path: "a.txt")))
        #expect(!exists(trace))
        await PRCheckout.remove(checkout)
    }

    @Test func removesOnlyCheckoutsWhoseAppHasQuit() async throws {
        defer { repositories.remove() }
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
        defer { repositories.remove() }
        try FileManager.default.createDirectory(at: clone, withIntermediateDirectories: true)
        try await repositories.git(clone, "init", "--quiet")
        try await repositories.git(clone, "remote", "add", "origin", "git@github.com:example/other.git")
        #expect(await LocalRepository.find(for: .example(), in: [root]) == nil)
        #expect(await LocalRepository.find(for: .example(), in: []) == nil)
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }
}
