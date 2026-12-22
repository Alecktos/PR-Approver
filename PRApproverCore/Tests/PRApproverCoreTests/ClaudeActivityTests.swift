import Foundation
import Testing

@testable import PRApproverCore

struct ClaudeActivityTests {
    let checkout = PRCheckout(commit: "abc123", folder: URL(filePath: "/checkouts/1"))

    @Test func showsWhatClaudeDoesWithItsTools() {
        let activity = activity(from: [
            tool("Read", #"{"file_path":"/checkouts/1/changes.diff"}"#),
            tool("Read", #"{"file_path":"/checkouts/1/code/Sources/main.go"}"#),
            tool("Grep", #"{"pattern":"load\\(","path":"/checkouts/1/code"}"#),
            tool("Edit", #"{"file_path":"/checkouts/1/code/a.txt","old_string":"a","new_string":"b"}"#),
            tool("Bash", #"{"command":"gh pr view 7","description":"View it"}"#),
            #"{"type":"user","message":{"role":"user","content":[{"type":"tool_result","content":"ok"}]}}"#,
        ])
        #expect(
            activity.entries == [
                .step(.readDiff), .step(.read(path: "Sources/main.go")), .step(.search(pattern: #"load\("#)),
                .step(.edit(path: "a.txt")), .step(.run(command: "gh pr view 7")),
            ])
    }

    @Test func showsTextAsItIsWrittenAndOnlyOnce() {
        let activity = activity(from: [
            event(#"{"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}"#),
            event(#"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"It adds"}}"#),
            event(#"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":" a thing."}}"#),
            #"{"type":"assistant","message":{"content":[{"type":"text","text":"It adds a thing."}]}}"#,
        ])
        #expect(activity.entries == [.text("It adds a thing.")])
    }

    @Test func showsTheLatestStructuredAnswer() throws {
        let start = event(
            #"{"type":"content_block_start","index":1,"content_block":{"type":"tool_use","name":"StructuredOutput","input":{}}}"#)
        let activity = activity(from: [
            start,
            event(#"{"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"{\"summary\":\"Wrong"}}"#),
            event(#"{"type":"message_start"}"#),
            start,
            event(#"{"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"{\"summary\":\"Right"}}"#),
            event(#"{"type":"content_block_delta","index":0,"delta":{"type":"input_json_delta","partial_json":"another tool"}}"#),
        ])
        guard case .answer(let answer) = try #require(activity.entries.first) else { throw CancellationError() }
        #expect(activity.entries.count == 1)
        #expect(answer.parts.map(\.text) == ["Right"])
    }

    @Test func readsTheProseOfAnAnswerHoweverItIsCutUp() {
        let json =
            #"{"summary": "Says \"hi\" \ud83d\ude00\nå", "findings": [{"level": "nit", "line": 3, "title": "A: b", "details": "`x`"}]}"#
        for length in [1, 2, 3, 7, json.count] {
            var answer = StreamedAnswer()
            var rest = json[...]
            while !rest.isEmpty {
                answer.add(String(rest.prefix(length)))
                rest = rest.dropFirst(length)
                #expect("Says \"hi\" 😀\nå".hasPrefix(answer.parts.first?.text ?? ""))
            }
            #expect(answer.parts.map(\.text) == ["Says \"hi\" 😀\nå", "A: b", "`x`"])
            #expect(answer.parts.map(\.isTitle) == [false, true, false])
        }
    }

    @Test func staysWithTheReviewWhenItIsSavedAndTranslated() throws {
        var answer = StreamedAnswer()
        answer.add(#"{"summary": "Adds a thing."}"#)
        let entries: [ClaudeActivity.Entry] = [.step(.readDiff), .step(.read(path: "a.txt")), .text("Hm."), .answer(answer)]
        var review = PRReview(
            commit: "abc123", date: .distantPast, language: .english, summary: "Adds a thing.", findings: [],
            activity: ClaudeActivity(checkout: checkout, entries: entries)
        )
        try review.add(PRReview.Wording(summary: "Lägger till en sak.", findings: []), in: .swedish)
        let saved = try roundTrip(review)
        let translated = try #require(saved.in(.swedish))
        for entries in [saved.activity?.entries, translated.activity?.entries] {
            #expect(entries?.dropLast() == [.step(.readDiff), .step(.read(path: "a.txt")), .text("Hm.")])
            guard case .answer(let answer) = entries?.last else { throw CancellationError() }
            #expect(answer.parts.map(\.text) == ["Adds a thing."])
        }
    }

    @Test func keepsAReviewWhoseOutputCannotBeRead() throws {
        let review = try decode(
            PRReview.self,
            from: #"{"commit": "abc123", "date": 0, "summary": "Fine.", "findings": [], "activity": {"entries": [{"new": {}}]}}"#)
        #expect(review.summary == "Fine.")
        #expect(review.activity?.entries == nil)
    }

    private func activity(from lines: [String]) -> ClaudeActivity {
        var activity = ClaudeActivity(checkout: checkout)
        for line in lines { _ = activity.add(line: line) }
        return activity
    }

    private func tool(_ name: String, _ input: String) -> String {
        #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"1","name":"\#(name)","input":\#(input)}]}}"#
    }

    private func event(_ event: String) -> String {
        #"{"type":"stream_event","event":\#(event)}"#
    }
}
