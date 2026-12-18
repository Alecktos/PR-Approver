import Testing

@testable import PRApproverCore

struct SearchQueryTests {
    @Test func ignoresCaseAndAccents() {
        #expect(SearchQuery("cafe").matches("Ett CAFÉ i stan"))
    }

    @Test func anEmptyQueryMatchesNothing() {
        #expect(!SearchQuery("").matches("anything"))
    }

    @Test func findsPullRequestsByTitleRepositoryOrAuthor() {
        let pr = PullRequest.example()
        #expect(pr.matches(SearchQuery("thing")))
        #expect(pr.matches(SearchQuery("example/")))
        #expect(pr.matches(SearchQuery("someone")))
        #expect(!pr.matches(SearchQuery("nowhere")))
    }
}

struct DiffSearchTests {
    let files = [
        ChangedFile.changed("src/view.swift", patch: "@@ -1,2 +1,2 @@\n context\n-let old = 1\n+let new = 1"),
        ChangedFile.changed("README.md", patch: "@@ -1 +1 @@\n+Use the new cache"),
        ChangedFile.changed("src/cache.swift", patch: "@@ -0,0 +1 @@\n+struct Store {}"),
    ]

    @Test func keepsFilesWhosePathOrDiffMatches() {
        #expect(files.matching(SearchQuery("cache")).map(\.path) == ["README.md", "src/cache.swift"])
        #expect(files.matching(SearchQuery("NEW")).map(\.path) == ["src/view.swift", "README.md"])
    }

    @Test func listsMatchingLinesInTheFileTreesOrder() {
        #expect(
            files.matches(of: SearchQuery("new")) == [
                DiffMatch(path: "src/view.swift", line: 3),
                DiffMatch(path: "README.md", line: 1),
            ])
    }

    @Test func anEmptyQueryHasNoMatches() {
        #expect(files.matches(of: SearchQuery("")).isEmpty)
    }
}

extension ChangedFile {
    fileprivate static func changed(_ path: String, patch: String) -> ChangedFile {
        ChangedFile(path: path, previousPath: nil, status: .modified, additions: 1, deletions: 0, lines: DiffLine.lines(ofPatch: patch))
    }
}
