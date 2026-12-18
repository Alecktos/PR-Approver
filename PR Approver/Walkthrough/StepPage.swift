import PRApproverCore
import SwiftUI

struct StepPage: View {
    let flow: PRWalkthrough.Flow
    let step: Int
    let pr: PullRequest

    private var current: PRWalkthrough.Step { flow.steps[step] }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Text("\(flow.title) · Step \(step + 1) of \(flow.steps.count)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                RoleBadge(role: current.role)
            }
            FindableText(current.title)
                .font(.largeTitle.bold())
            fileLink
            FindableText(markdown(current.explanation))
                .font(.title3)
                .lineSpacing(3)
            if let watchFor = current.watchFor, !watchFor.isEmpty {
                WatchFor(text: watchFor)
            }
            if !current.lines.isEmpty {
                CodeExcerpt(lines: current.lines, language: SyntaxLanguage(path: current.path))
            }
            if flow.steps.indices.contains(step + 1) {
                Label {
                    FindableText(String(localized: "Then: \(flow.steps[step + 1].title)"))
                } icon: {
                    Image(systemName: "arrow.turn.down.right")
                }
                .foregroundStyle(.secondary)
            }
        }
        .textSelection(.enabled)
    }

    @ViewBuilder
    private var fileLink: some View {
        let location = current.firstLineNumber.map { "\(current.path):\($0)" } ?? current.path
        if let url = pr.changesURL(path: current.path, line: current.firstLineNumber) {
            Link(destination: url) {
                Label {
                    FindableText(location)
                } icon: {
                    Image(systemName: "doc.text")
                }
                .font(.callout.monospaced())
            }
            .help("Open in the PR’s Files Changed on GitHub")
        } else {
            Label {
                FindableText(location)
            } icon: {
                Image(systemName: "doc.text")
            }
            .font(.callout.monospaced())
            .foregroundStyle(.secondary)
        }
    }
}

private struct WatchFor: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "eye.fill")
                .font(.title3)
                .foregroundStyle(.attention)
            VStack(alignment: .leading, spacing: 4) {
                Text("Watch For").font(.headline)
                FindableText(markdown(text))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.attention.opacity(0.1), in: .rect(cornerRadius: 10))
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 10)
                .fill(Color.attention)
                .frame(width: 4)
        }
    }
}
