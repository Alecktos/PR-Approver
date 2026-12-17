import PRApproverCore
import SwiftUI

struct StopPage: View {
    let stop: PRWalkthrough.Stop
    let number: Int
    let count: Int
    let pr: PullRequest

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Text("Stop \(number) of \(count)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                RoleBadge(role: stop.role)
            }
            Text(stop.title)
                .font(.largeTitle.bold())
            fileLink
            Text(markdown(stop.explanation))
                .font(.title3)
                .lineSpacing(3)
            if let watchFor = stop.watchFor, !watchFor.isEmpty {
                WatchFor(text: watchFor)
            }
            if !stop.lines.isEmpty {
                CodeExcerpt(lines: stop.lines, language: SyntaxLanguage(path: stop.path))
            }
        }
        .textSelection(.enabled)
    }

    @ViewBuilder
    private var fileLink: some View {
        let location = stop.firstLineNumber.map { "\(stop.path):\($0)" } ?? stop.path
        if let url = pr.changesURL(path: stop.path, line: stop.firstLineNumber) {
            Link(destination: url) {
                Label(location, systemImage: "doc.text")
                    .font(.callout.monospaced())
            }
            .help("Open in the PR’s Files Changed on GitHub")
        } else {
            Label(location, systemImage: "doc.text")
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
                Text(markdown(text))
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
