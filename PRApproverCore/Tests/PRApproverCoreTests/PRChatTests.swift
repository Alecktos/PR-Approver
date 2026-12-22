import Foundation
import Testing

@testable import PRApproverCore

struct PRChatTests {
    @Test func waitsForAReplyToTheLastQuestion() {
        var chat = PRChat()
        #expect(chat.unanswered == nil)

        chat.ask("Why?", about: .file(path: "main.go"))
        #expect(chat.unanswered?.text == "Why?")
        #expect(chat.unanswered?.subject == .file(path: "main.go"))

        chat.addReply("Because.")
        #expect(chat.unanswered == nil)
        #expect(chat.messages.map(\.author) == [.developer, .claude])
    }

    @Test func startsANewSessionUntilClaudeHasReplied() {
        var chat = PRChat()
        let first = chat.session
        chat.replaceUnstartedSession()
        #expect(chat.session != first)

        chat.addReply("Hi.")
        let started = chat.session
        chat.replaceUnstartedSession()
        #expect(chat.isStarted)
        #expect(chat.session == started)
    }

    @Test func readsMessagesSavedBeforeTheyHadASubject() throws {
        let message = try decode(
            PRChat.Message.self,
            from: """
                {"id": "6F1D7E2A-3C4B-4E5F-8A9B-0C1D2E3F4A5B", "author": "developer", "text": "Why?", "date": 0}
                """)
        #expect(message.subject == nil)
    }

    @Test func keepsTheConversationWhenSaved() throws {
        var chat = PRChat()
        chat.ask("What about these?", about: .lines(PRChat.Lines(path: "main.go", range: 2...3, numbers: "11–12", excerpt: "+a\n+b")))
        chat.addReply("They're fine.")

        let saved = try roundTrip(chat)
        #expect(saved.session == chat.session)
        #expect(saved.isStarted)
        #expect(saved.messages.map(\.text) == ["What about these?", "They're fine."])
        #expect(saved.messages[0].subject == chat.messages[0].subject)
    }

    @Test func keepsWhatClaudeDidBesidesTheReply() throws {
        let activity = ClaudeActivity(checkout: nil, entries: [.text("Let me look."), .step(.readDiff), .text("They're fine.\n")])
        var chat = PRChat()
        chat.ask("Are the tests OK?", about: .pullRequest)
        chat.addReply("They're fine.", activity: activity)
        #expect(try roundTrip(chat).messages.last?.activity?.entries == [.text("Let me look."), .step(.readDiff)])
    }
}
