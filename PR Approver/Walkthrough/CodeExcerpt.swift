import PRApproverCore
import SwiftUI

/// Lines from the diff, with added lines in blue marked + and removed lines in
/// orange marked −, so the difference doesn't rest on red and green.
struct CodeExcerpt: View {
    let lines: [PRWalkthrough.Line]
    let language: SyntaxLanguage?

    private var texts: [AttributedString] {
        guard let language else { return lines.map { AttributedString($0.text) } }
        return SyntaxHighlighter(language: language).highlight(lines.map { ($0.kind.side, $0.text) })
    }

    var body: some View {
        let texts = texts
        VStack(alignment: .leading, spacing: 0) {
            ForEach(lines.indices, id: \.self) { index in
                CodeLine(line: lines[index], text: texts[index])
            }
        }
        .padding(.vertical, 8)
        .font(.system(.callout, design: .monospaced))
        .background(.background.secondary)
        .clipShape(.rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10).strokeBorder(.separator)
        }
    }
}

private struct CodeLine: View {
    let line: PRWalkthrough.Line
    let text: AttributedString

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(line.number.map(String.init) ?? " ")
                .foregroundStyle(.tertiary)
                .frame(width: 44, alignment: .trailing)
                .padding(.trailing, 10)
            Text(marker)
                .fontWeight(.bold)
                .foregroundStyle(tint ?? .secondary)
                .frame(width: 18, alignment: .leading)
            FindableText(line.text.isEmpty ? AttributedString(" ") : text)
                .padding(.trailing, 12)
        }
        .padding(.vertical, 1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((tint ?? .clear).opacity(0.14))
        .overlay(alignment: .leading) {
            if let tint {
                Rectangle().fill(tint).frame(width: 3)
            }
        }
    }

    private var marker: String {
        switch line.kind {
        case .added: "+"
        case .removed: "−"
        case .context: " "
        }
    }

    private var tint: Color? {
        switch line.kind {
        case .added: .positive
        case .removed: .attention
        case .context: nil
        }
    }
}

extension PRWalkthrough.Kind {
    fileprivate var side: DiffSide {
        switch self {
        case .added: .added
        case .removed: .removed
        case .context: .both
        }
    }
}
