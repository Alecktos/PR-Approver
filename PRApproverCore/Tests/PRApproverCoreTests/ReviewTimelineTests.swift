import Testing

@testable import PRApproverCore

struct ReviewTimelineTests {
    private let requested = review("CHANGES_REQUESTED", by: "me")

    @Test func awaitsChangesRightAfterTheyAreRequested() throws {
        #expect(try awaits([Self.comment(by: "author"), requested]))
    }

    @Test func awaitsNothingWithoutARequestFromTheUser() throws {
        #expect(try !awaits([]))
        #expect(try !awaits([Self.review("CHANGES_REQUESTED", by: "someone")]))
        #expect(try !awaits([Self.review("COMMENTED", by: "me")]))
    }

    @Test func stopsWaitingAtANewCommit() throws {
        #expect(try !awaits([requested], head: "newer"))
    }

    @Test func stopsWaitingWhenSomeoneElseActs() throws {
        #expect(try !awaits([requested, Self.comment(by: "author")]))
        #expect(try !awaits([requested, Self.review("COMMENTED", by: "author")]))
        #expect(try !awaits([requested, Self.comment(by: nil)]))
    }

    @Test func keepsWaitingThroughTheUsersOwnCommentsAndBots() throws {
        #expect(try awaits([requested, Self.review("COMMENTED", by: "me"), Self.comment(by: "me"), Self.comment(by: "ci", type: "Bot")]))
    }

    @Test func followsTheUsersLatestVerdict() throws {
        #expect(try !awaits([requested, Self.review("APPROVED", by: "me")]))
        #expect(try !awaits([Self.review("DISMISSED", by: "me")]))
        #expect(try awaits([Self.review("APPROVED", by: "me"), requested]))
    }

    private func awaits(_ items: [String], head: String = "reviewed") throws -> Bool {
        try decode(ReviewTimeline.self, from: #"{"nodes": [\#(items.joined(separator: ","))]}"#).awaitsRequestedChanges(onHead: head)
    }

    private static func review(_ state: String, by login: String) -> String {
        #"{"state": "\#(state)", "viewerDidAuthor": \#(login == "me"), "commit": {"oid": "reviewed"}, "author": \#(author(login))}"#
    }

    /// GitHub gives no author when the account has been deleted.
    private static func comment(by login: String?, type: String = "User") -> String {
        #"{"author": \#(login.map { author($0, type: type) } ?? "null")}"#
    }

    private static func author(_ login: String, type: String = "User") -> String {
        #"{"__typename": "\#(type)", "login": "\#(login)"}"#
    }
}
