import PRApproverCore
import SwiftUI

extension EnvironmentValues {
    /// What the developer looks for with Find, which `FindableText` marks.
    @Entry var findQuery = SearchQuery("")
}

extension AttributedString {
    /// Marks each occurrence of the query in yellow, as Find does on the Mac,
    /// and more strongly where it's the match Find Next went to.
    func highlighting(_ query: SearchQuery, isCurrent: Bool = false) -> AttributedString {
        guard !query.isEmpty else { return self }
        var marked = self
        var rest = marked.startIndex..<marked.endIndex
        while let match = marked[rest].range(of: query.text, options: SearchQuery.options), !match.isEmpty {
            marked[match].backgroundColor = isCurrent ? .yellow : .yellow.opacity(0.35)
            if isCurrent { marked[match].foregroundColor = .black }
            rest = match.upperBound..<marked.endIndex
        }
        return marked
    }
}

/// Text that marks what the developer looks for with Find.
struct FindableText: View {
    let text: AttributedString
    @Environment(\.findQuery) private var query

    init(_ text: AttributedString) {
        self.text = text
    }

    init(_ text: String) {
        self.text = AttributedString(text)
    }

    var body: some View {
        Text(text.highlighting(query))
    }
}
