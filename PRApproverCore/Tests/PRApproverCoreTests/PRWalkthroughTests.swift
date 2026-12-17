import Foundation
import Testing

@testable import PRApproverCore

struct PRWalkthroughTests {
    let walkthrough = PRWalkthrough(
        commit: "abc123", date: .distantPast, language: .swedish, overview: "Lägger till en sak.",
        stops: [
            PRWalkthrough.Stop(
                title: "Startpunkt", role: .entryPoint, path: "main.go", explanation: "Här börjar det.", watchFor: nil,
                lines: [
                    PRWalkthrough.Line(kind: .removed, number: nil, text: "old()"),
                    PRWalkthrough.Line(kind: .added, number: 4, text: "new()"),
                ]
            )
        ]
    )

    @Test func readsWalkthroughsSavedBeforeTranslationsInTheAppsLanguage() throws {
        let old = try decode(
            PRWalkthrough.self,
            from: """
                {"commit": "abc123", "date": 0, "overview": "Adds a thing.", "stops": []}
                """)
        #expect(old.language == .app)
    }

    @Test func showsATranslationWithTheOriginalsCode() throws {
        var walkthrough = walkthrough
        try walkthrough.add(
            PRWalkthrough.Wording(
                overview: "Adds a thing.",
                stops: [PRWalkthrough.StopWording(title: "Entry point", explanation: "It starts here.", watchFor: "Nil input.")]
            ),
            in: .english
        )
        let translated = try #require(walkthrough.in(.english))
        #expect(translated.overview == "Adds a thing.")
        #expect(translated.stops.map(\.title) == ["Entry point"])
        #expect(translated.stops.map(\.watchFor) == ["Nil input."])
        #expect(translated.stops.map(\.lines) == walkthrough.stops.map(\.lines))
        #expect(translated.stops.map(\.role) == [.entryPoint])
    }

    @Test func refusesATranslationWithOtherStops() {
        var walkthrough = walkthrough
        #expect(throws: TranslationError.self) {
            try walkthrough.add(PRWalkthrough.Wording(overview: "Nothing.", stops: []), in: .english)
        }
    }

    @Test func startsAtTheFirstNumberedLine() {
        #expect(walkthrough.stops[0].firstLineNumber == 4)
    }
}
