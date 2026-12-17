import Foundation
import Testing

@testable import PRApproverCore

struct PRReviewTests {
    let review = PRReview(
        commit: "abc123", date: .distantPast, language: .english, summary: "Adds a thing.",
        findings: [
            PRReview.Finding(
                level: .shouldFix, category: "Bug", title: "Off by one", path: "main.go", line: 3,
                details: "The loop skips the last item.", fix: "Use `<=`.", comment: nil
            )
        ]
    )

    let swedish = PRReview.Wording(
        summary: "Lägger till en sak.",
        findings: [PRReview.FindingWording(title: "Ett fel för mycket", details: "Loopen hoppar över sista.", fix: "Använd `<=`.")]
    )

    @Test func readsReviewsSavedBeforeTranslationsAsEnglish() throws {
        let old = try decode(
            PRReview.self,
            from: """
                {"commit": "abc123", "date": 0, "summary": "Adds a thing.", "findings": []}
                """)
        #expect(old.language == .english)
        #expect(!old.hasWording(in: .swedish))
    }

    @Test func isOnlyInItsOwnLanguageUntilTranslated() {
        #expect(review.in(.english)?.summary == "Adds a thing.")
        #expect(review.in(.swedish) == nil)
    }

    @Test func showsATranslationWithTheOriginalsPlaces() throws {
        var review = review
        try review.add(swedish, in: .swedish)
        let translated = try #require(review.in(.swedish))
        #expect(translated.language == .swedish)
        #expect(translated.summary == "Lägger till en sak.")
        #expect(translated.findings.map(\.title) == ["Ett fel för mycket"])
        #expect(translated.findings.map(\.location) == ["main.go:3"])
        #expect(translated.findings.map(\.level) == [.shouldFix])
    }

    @Test func keepsTranslationsWhenSaved() throws {
        var review = review
        try review.add(swedish, in: .swedish)
        #expect(try roundTrip(review).in(.swedish)?.summary == "Lägger till en sak.")
    }

    @Test func refusesATranslationWithOtherFindings() {
        var review = review
        #expect(throws: TranslationError.self) {
            try review.add(PRReview.Wording(summary: "Inget.", findings: []), in: .swedish)
        }
    }

    @Test func isOutdatedOnceThePRMovesOn() {
        #expect(!review.isOutdated(for: .example(headCommit: "abc123")))
        #expect(review.isOutdated(for: .example(headCommit: "def456")))
    }

    @Test func writesAGitHubComment() {
        #expect(
            review.findings[0].commentBody(in: .english) == """
                **Should fix · Bug: Off by one**

                The loop skips the last item.

                **Fix:** Use `<=`.
                """)
    }

    @Test func labelsAGitHubCommentInTheFindingsLanguage() {
        #expect(review.findings[0].commentBody(in: .swedish).hasPrefix("**Bör åtgärdas · Bugg: "))
        #expect(review.findings[0].commentBody(in: .swedish).contains("**Åtgärd:** "))
    }
}
