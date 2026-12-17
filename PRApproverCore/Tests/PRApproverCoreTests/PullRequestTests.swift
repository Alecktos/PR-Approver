import Foundation
import Testing

@testable import PRApproverCore

struct PullRequestTests {
    @Test func linksToAFileByTheHashOfItsPath() {
        #expect(
            PullRequest.example().changesURL(path: "README.md", line: nil)?.absoluteString
                == "https://github.com/example/app/pull/7/files#diff-b335630551682c19a781afebcf4d07bf978fb1f8ac04c6bf87428ed5106870f5"
        )
    }

    @Test func linksToALineOfTheNewFile() {
        #expect(
            PullRequest.example().changesURL(path: "src/app/main.go", line: 12)?.absoluteString
                == "https://github.com/example/app/pull/7/files#diff-82fb06ca59d862a6b335d1cb122821689cd239e8124973638281a153f79c17feR12"
        )
    }
}
