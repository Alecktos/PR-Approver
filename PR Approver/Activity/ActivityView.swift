import PRApproverCore
import SwiftUI

/// What Claude is doing right now: a title, and under it each step it takes
/// and the text it writes, as it happens.
struct ActivityView: View {
    let title: LocalizedStringKey
    let activity: ClaudeActivity?
    var maxHeight: CGFloat = 280

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(title)
            }
            if let activity, !activity.entries.isEmpty {
                ActivityBox(activity: activity, maxHeight: maxHeight)
                    .defaultScrollAnchor(.bottom)
                    .defaultScrollAnchor(.top, for: .alignment)
            }
        }
    }
}

/// What Claude did and wrote in a run that's over, folded away until the user wants to see it.
struct FinishedActivity: View {
    let activity: ClaudeActivity?

    var body: some View {
        if let activity, !activity.entries.isEmpty {
            DisclosureGroup("Claude’s Output") {
                ActivityBox(activity: activity, maxHeight: 420)
                    .padding(.top, 6)
            }
        }
    }
}

private struct ActivityBox: View {
    let activity: ClaudeActivity
    let maxHeight: CGFloat

    var body: some View {
        ScrollView {
            ActivityLog(activity: activity)
                .padding(12)
        }
        .frame(maxHeight: maxHeight)
        .background(.background.secondary, in: .rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10).strokeBorder(.separator)
        }
    }
}

/// The steps Claude has taken and the text it has written, in order.
struct ActivityLog: View {
    let activity: ClaudeActivity

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(activity.entries.enumerated()), id: \.offset) { _, entry in
                switch entry {
                case .step(let step): StepLabel(step: step)
                case .text(let text): MarkdownView(text: text)
                case .answer(let answer): AnswerText(answer: answer)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct AnswerText: View {
    let answer: StreamedAnswer

    var body: some View {
        ForEach(Array(answer.parts.enumerated()), id: \.offset) { _, part in
            Text(markdown(part.text))
                .fontWeight(part.isTitle ? .semibold : nil)
                .padding(.top, part.isTitle ? 6 : 0)
        }
    }
}

private struct StepLabel: View {
    let step: ClaudeActivity.Step

    var body: some View {
        label
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
    }

    @ViewBuilder
    private var label: some View {
        switch step {
        case .readDiff: Label("Reads the PR’s diff", systemImage: "plus.forwardslash.minus")
        case .read(let path): Label("Reads \(code(path))", systemImage: "doc.text").help(path)
        case .search(let pattern): Label("Searches for \(code(pattern))", systemImage: "magnifyingglass").help(pattern)
        case .findFiles(let pattern): Label("Looks for files named \(code(pattern))", systemImage: "folder").help(pattern)
        case .edit(let path): Label("Changes \(code(path))", systemImage: "pencil").help(path)
        case .run(let command): Label("Runs \(code(command))", systemImage: "terminal").help(command)
        }
    }

    private func code(_ text: String) -> Text {
        Text(verbatim: text).monospaced()
    }
}
