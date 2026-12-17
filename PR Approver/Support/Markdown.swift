import PRApproverCore
import SwiftUI

/// Claude's Markdown, with fenced code blocks shown as code and the rest as
/// inline Markdown, which is as much as `Text` can show.
struct MarkdownView: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .prose(let prose):
                    Text(markdown(prose))
                case .code(let code, let language):
                    ScrollView(.horizontal) {
                        Text(language.map { SyntaxHighlighter(language: $0).highlight(code) } ?? AttributedString(code))
                            .font(.system(.callout, design: .monospaced))
                            .padding(10)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.background.secondary, in: .rect(cornerRadius: 8))
                }
            }
        }
        .textSelection(.enabled)
    }

    private enum Block {
        case prose(String)
        case code(String, SyntaxLanguage?)
    }

    private var blocks: [Block] {
        var blocks: [Block] = []
        var lines: [Substring] = []
        var isInCode = false
        var codeLanguage: SyntaxLanguage?
        func finishBlock() {
            let content = lines.joined(separator: "\n")
            if isInCode {
                blocks.append(.code(content, codeLanguage))
            } else if !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                blocks.append(.prose(content.trimmingCharacters(in: .newlines)))
            }
            lines = []
        }
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                finishBlock()
                isInCode.toggle()
                codeLanguage = isInCode ? SyntaxLanguage(fenceInfo: String(trimmed.dropFirst(3))) : nil
            } else {
                lines.append(line)
            }
        }
        finishBlock()
        return blocks
    }
}

func markdown(_ text: String) -> AttributedString {
    let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
    return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
}
