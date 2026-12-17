import SwiftUI
import Testing

@testable import PRApproverCore

struct SyntaxHighlighterTests {
    @Test func coloursEachKindOfToken() {
        let code = SyntaxHighlighter(language: .go).highlight("func main() { return 42 } // done")
        #expect(code.keywords == ["func", "return"])
        #expect(code.text(coloured: .indigo) == ["main"])
        #expect(code.text(coloured: .blue) == ["42"])
        #expect(code.comments == ["// done"])
    }

    @Test func carriesABlockCommentOverLines() {
        let code = SyntaxHighlighter(language: .swift).highlight("a /* start\nstill\nend */ b")
        #expect(code.comments == ["/* start", "still", "end */"])
    }

    @Test func takesBackslashesInGoRawStringsAsTheyAre() {
        let code = SyntaxHighlighter(language: .go).highlight("x := `a\\`\ny := 1")
        #expect(code.text(coloured: .brown) == ["`a\\`"])
        #expect(code.text(coloured: .blue) == ["1"])
    }

    @Test func matchesPHPKeywordsInAnyCase() {
        let code = SyntaxHighlighter(language: .php).highlight("FUNCTION f() # note")
        #expect(code.keywords == ["FUNCTION"])
        #expect(code.comments == ["# note"])
    }

    @Test func coloursSwiftAttributesAndDirectives() {
        let code = SyntaxHighlighter(language: .swift).highlight("#if DEBUG\n@MainActor")
        #expect(code.text(coloured: .purple) == ["#if", "@MainActor"])
    }

    @Test func followsEachSideOfADiffOnItsOwn() {
        let lines = SyntaxHighlighter(language: .swift).highlight([
            (side: .removed, text: "/* removed"),
            (side: .added, text: "let x = 1"),
            (side: .hunk, text: "@@ -1 +1 @@"),
            (side: .removed, text: "let y = 2"),
        ])
        #expect(lines[1].keywords == ["let"])
        #expect(lines[3].comments.isEmpty)
    }

    @Test(arguments: [
        ("src/App.TSX", SyntaxLanguage.typeScript),
        ("cmd/main.go", .go),
        ("web/index.mjs", .javaScript),
        ("Sources/App.swift", .swift),
    ])
    func findsTheLanguageOfAPath(path: String, language: SyntaxLanguage) {
        #expect(SyntaxLanguage(path: path) == language)
    }

    @Test func highlightsNoLanguageForOtherFiles() {
        #expect(SyntaxLanguage(path: "Makefile") == nil)
        #expect(SyntaxLanguage(path: "notes.d/README") == nil)
    }

    @Test func findsTheLanguageOfACodeBlock() {
        #expect(SyntaxLanguage(fenceInfo: "golang") == .go)
        #expect(SyntaxLanguage(fenceInfo: "swift title=App.swift") == .swift)
        #expect(SyntaxLanguage(fenceInfo: "") == nil)
    }
}

extension AttributedString {
    fileprivate var keywords: [String] { text { $0.inlinePresentationIntent == .stronglyEmphasized } }
    fileprivate var comments: [String] { text { $0.inlinePresentationIntent == .emphasized } }

    fileprivate func text(coloured color: Color) -> [String] {
        text { $0.swiftUI.foregroundColor == color }
    }

    fileprivate func text(where matches: (Runs.Run) -> Bool) -> [String] {
        runs.filter(matches).map { String(self[$0.range].characters) }
    }
}
