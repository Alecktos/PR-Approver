import Foundation
import Testing

@testable import PRApproverCore

struct PRWalkthroughTests {
    let walkthrough = PRWalkthrough(
        commit: "abc123", date: .distantPast, language: .swedish, overview: "Lägger till en sak.",
        flows: [
            PRWalkthrough.Flow(
                title: "Spara en sak", story: "Knappen sparar saken.",
                steps: [
                    PRWalkthrough.Step(
                        title: "Startpunkt", role: .entryPoint, path: "main.go", explanation: "Här börjar det.", watchFor: nil,
                        lines: [
                            PRWalkthrough.Line(kind: .removed, number: nil, text: "old()"),
                            PRWalkthrough.Line(kind: .added, number: 4, text: "new()"),
                        ]
                    )
                ]
            )
        ]
    )

    @Test func showsATranslationWithTheOriginalsCode() throws {
        var walkthrough = walkthrough
        try walkthrough.add(
            PRWalkthrough.Wording(
                overview: "Adds a thing.",
                flows: [
                    PRWalkthrough.FlowWording(
                        title: "Saving a thing", story: "The button saves the thing.",
                        steps: [PRWalkthrough.StepWording(title: "Entry point", explanation: "It starts here.", watchFor: "Nil input.")]
                    )
                ]
            ),
            in: .english
        )
        let translated = try #require(walkthrough.in(.english))
        #expect(translated.overview == "Adds a thing.")
        #expect(translated.flows.map(\.title) == ["Saving a thing"])
        #expect(translated.flows.map(\.story) == ["The button saves the thing."])
        let steps = try #require(translated.flows.first).steps
        #expect(steps.map(\.title) == ["Entry point"])
        #expect(steps.map(\.watchFor) == ["Nil input."])
        #expect(steps.map(\.lines) == walkthrough.flows[0].steps.map(\.lines))
        #expect(steps.map(\.role) == [.entryPoint])
    }

    @Test func refusesATranslationWithOtherFlows() {
        var walkthrough = walkthrough
        #expect(throws: TranslationError.self) {
            try walkthrough.add(PRWalkthrough.Wording(overview: "Nothing.", flows: []), in: .english)
        }
    }

    @Test func refusesATranslationWithOtherSteps() {
        var walkthrough = walkthrough
        #expect(throws: TranslationError.self) {
            try walkthrough.add(
                PRWalkthrough.Wording(
                    overview: "Nothing.", flows: [PRWalkthrough.FlowWording(title: "Saving", story: "Saves.", steps: [])]
                ),
                in: .english
            )
        }
    }

    @Test func startsAtTheFirstNumberedLine() {
        #expect(walkthrough.flows[0].steps[0].firstLineNumber == 4)
    }

    @Test func keepsWhatClaudeDidWhenSaved() throws {
        var walkthrough = walkthrough
        walkthrough.activity = ClaudeActivity(checkout: nil, entries: [.step(.readDiff)])
        #expect(try roundTrip(walkthrough).activity?.entries == [.step(.readDiff)])
    }
}
