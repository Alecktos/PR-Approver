import Foundation

@testable import PRApproverCore

/// An origin with a PR, and a clone of it, in a temporary folder.
struct TestRepositories {
    let folder = URL.temporaryDirectory.appending(path: "TestRepositories-\(UUID().uuidString)", directoryHint: .isDirectory)
    var origin: URL { folder.appending(path: "origin") }
    var root: URL { folder.appending(path: "code") }
    var clone: URL { root.appending(path: "github.com/example/app") }
    var checkouts: URL { folder.appending(path: "checkouts") }
    var checkout: URL { checkouts.appending(path: "1") }

    /// The clone's remote has the PR's GitHub address, which git swaps for the origin's folder.
    func makeOriginAndClone() async throws {
        try FileManager.default.createDirectory(at: origin, withIntermediateDirectories: true)
        try await git(origin, "init", "--quiet", "--initial-branch=main")
        try await commit("first\n", to: "a.txt")
        try await git(origin, "clone", "--quiet", "--origin", "upstream", origin.path(), clone.path())
        try await git(clone, "remote", "set-url", "upstream", "https://github.com/example/app.git")
        try await git(clone, "config", "url.\(origin.path()).insteadOf", "https://github.com/example/app.git")
        try await git(origin, "branch", "feature")
        try await commitToPR("changed\n")
        try await git(origin, "checkout", "--quiet", "main")
        try await commit("main\n", to: "only-on-main.txt")
    }

    @discardableResult
    func commitToPR(_ text: String) async throws -> String {
        try await git(origin, "checkout", "--quiet", "feature")
        try await commit(text, to: "a.txt")
        try await git(origin, "update-ref", "refs/pull/7/head", "HEAD")
        return try await git(origin, "rev-parse", "HEAD")
    }

    func commit(_ text: String, to file: String) async throws {
        try text.write(to: origin.appending(path: file), atomically: true, encoding: .utf8)
        try await git(origin, "add", ".")
        try await git(
            origin, "-c", "user.name=Test", "-c", "user.email=test@example.com", "-c", "commit.gpgsign=false",
            "commit", "--quiet", "--message", "Change \(file)"
        )
    }

    func remove() {
        try? FileManager.default.removeItem(at: folder)
    }

    @discardableResult
    func git(_ folder: URL, _ arguments: String...) async throws -> String {
        try await Git(folder: folder).run(arguments)
    }
}
