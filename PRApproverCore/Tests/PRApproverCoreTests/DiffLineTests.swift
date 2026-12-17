import Testing

@testable import PRApproverCore

struct DiffLineTests {
    let lines = DiffLine.lines(
        ofPatch: """
            @@ -10,3 +10,4 @@ func f()
             context
            -old
            +new
            +added
            \\ No newline at end of file
             end
            """)

    @Test func numbersLinesAsInTheOldAndNewFile() {
        #expect(
            lines == [
                DiffLine(kind: .hunk, oldNumber: nil, newNumber: nil, text: "@@ -10,3 +10,4 @@ func f()"),
                DiffLine(kind: .context, oldNumber: 10, newNumber: 10, text: "context"),
                DiffLine(kind: .removed, oldNumber: 11, newNumber: nil, text: "old"),
                DiffLine(kind: .added, oldNumber: nil, newNumber: 11, text: "new"),
                DiffLine(kind: .added, oldNumber: nil, newNumber: 12, text: "added"),
                DiffLine(kind: .context, oldNumber: 12, newNumber: 13, text: "end"),
            ])
    }

    @Test func showsTheNumbersOfPickedLines() {
        #expect(lines.numbers(in: 1...4) == "10–12")
        #expect(lines.numbers(in: 3...3) == "11")
    }

    @Test func aHunkHeaderAloneHasNoNumbers() {
        #expect(lines.numbers(in: 0...0) == nil)
    }

    @Test func marksDiffTextBySide() {
        #expect(lines[1...3].map(\.diffText) == [" context", "-old", "+new"])
    }
}
