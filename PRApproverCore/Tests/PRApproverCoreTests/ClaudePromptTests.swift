import Foundation
import Testing

@testable import PRApproverCore

struct ClaudePromptTests {
    let pr = URL(string: "https://github.com/example/app/pull/7")!

    @Test func quotesPickedLinesAsADiff() {
        let lines = PRChat.Lines(path: "main.go", range: 2...3, numbers: "11–12", excerpt: "-old()\n+new()")
        let question = ClaudePrompt.question("Is this safe?", about: .lines(lines))
        #expect(question.contains("`main.go`"))
        #expect(question.contains("lines 11–12"))
        #expect(question.contains("```diff\n-old()\n+new()\n```"))
        #expect(question.hasSuffix("\n\nIs this safe?"))
    }

    @Test func givesTheChatClaudesEarlierFindings() {
        let review = PRReview(
            commit: "abc123", date: .distantPast, language: .english, summary: "Adds a thing.",
            findings: [
                PRReview.Finding(
                    level: .blocking, category: "Bug", title: "Crash", path: "main.go", line: 3,
                    details: "It crashes.", fix: "Don't.", comment: nil
                )
            ]
        )
        let prompt = ClaudePrompt.chatting(about: pr, review: review, firstMessage: "Hi")
        #expect(prompt.contains("1. [blocking, Bug] Crash (main.go:3): It crashes. Fix: Don't."))
        #expect(prompt.hasSuffix("Hi"))
    }

    @Test func leavesOutTheReviewWhenThereIsNone() {
        #expect(!ClaudePrompt.chatting(about: pr, review: nil, firstMessage: "Hi").contains("Your Earlier Review"))
    }

    @Test func asksForTheChosenLanguage() {
        #expect(ClaudePrompt.reviewing(pr, in: .swedish).contains("in Swedish"))
        #expect(ClaudePrompt.walkingThrough(pr, in: .english).contains("in English"))
        #expect(ClaudePrompt.translating("{}", from: .english, to: .swedish).contains("from English to Swedish"))
    }

    @Test func readsTheCheckoutInsteadOfGitHubWhenThereIsOne() {
        let checkout = PRCheckout(commit: "abc123", folder: URL(filePath: "/checkouts/1"))
        let prompts = [
            ClaudePrompt.reviewing(pr, in: .english, checkout: checkout),
            ClaudePrompt.walkingThrough(pr, in: .english, checkout: checkout),
            ClaudePrompt.chatting(about: pr, review: nil, checkout: checkout, firstMessage: "Hi"),
            ClaudePrompt.continuing(with: "Hi", checkout: checkout),
        ]
        for prompt in prompts {
            #expect(prompt.contains("/checkouts/1/code"))
            #expect(prompt.contains("/checkouts/1/changes.diff"))
            #expect(prompt.contains("abc123"))
            #expect(!prompt.contains("Never read, search or check out code locally"))
        }
        #expect(ClaudePrompt.reviewing(pr, in: .english).contains("Never read, search or check out code locally"))
        #expect(ClaudePrompt.continuing(with: "Hi", checkout: nil) == "Hi")
    }
}
