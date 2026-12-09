import SwiftUI

/// Shows Claude's review of the selected pull request.
struct ReviewInspector: View {
    let pr: PullRequest?
    let reviews: PRReviews

    var body: some View {
        if let pr {
            ScrollView {
                ReviewDetail(pr: pr, reviews: reviews)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            ContentUnavailableView(
                "No PR Selected",
                systemImage: "text.bubble",
                description: Text("Select a PR to see Claude’s review of it.")
            )
        }
    }
}

private struct ReviewDetail: View {
    let pr: PullRequest
    let reviews: PRReviews

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(pr.title).font(.title3.weight(.semibold))
                Text(verbatim: "\(pr.repository) #\(pr.number)").foregroundStyle(.secondary)
            }
            activity
            if let review = reviews.reviews[pr.id] {
                ReviewContent(review: review, pr: pr)
            }
            Button(reviews.reviews[pr.id] == nil ? "Review with Claude" : "Review Again") {
                reviews.reviewAgain([pr])
            }
            .disabled(reviews.reviewing == pr.id || reviews.isQueued(pr.id))
        }
        .textSelection(.enabled)
    }

    @ViewBuilder
    private var activity: some View {
        if reviews.reviewing == pr.id {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Claude is reviewing this PR…")
            }
        } else if reviews.isQueued(pr.id) {
            Label("Waiting for Claude’s review", systemImage: "clock")
        } else if let failure = reviews.failures[pr.id] {
            Label(failure, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.attention)
        } else if reviews.reviews[pr.id] == nil {
            Text("Claude hasn’t reviewed this PR.").foregroundStyle(.secondary)
        }
    }
}

private struct ReviewContent: View {
    let review: PRReview
    let pr: PullRequest

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Reviewed \(review.date, format: .relative(presentation: .named))")
                    .foregroundStyle(.secondary)
                if review.isOutdated(for: pr) {
                    Label("The PR has new commits since this review.", systemImage: "clock.arrow.circlepath")
                        .foregroundStyle(.attention)
                }
            }
            Text(markdown(review.summary))
            if review.findings.isEmpty {
                Label("No findings", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.positive)
            }
            ForEach(review.findings, id: \.self) { finding in
                FindingView(finding: finding, pr: pr)
            }
        }
    }
}

private struct FindingView: View {
    let finding: PRReview.Finding
    let pr: PullRequest

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    LevelLabel(level: finding.level)
                    Text(finding.category).foregroundStyle(.secondary)
                }
                .font(.subheadline.weight(.medium))
                Text(finding.title).font(.headline)
                if let location = finding.location, let url = finding.url(in: pr) {
                    Link(location, destination: url)
                        .font(.caption.monospaced())
                }
                Text(markdown(finding.details))
                Text("\(Text("Fix:").bold()) \(markdown(finding.fix))")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }
}

private struct LevelLabel: View {
    let level: PRReview.Level

    var body: some View {
        switch level {
        case .blocking: Label("Blocking", systemImage: "xmark.octagon.fill").foregroundStyle(.attention)
        case .shouldFix: Label("Should fix", systemImage: "exclamationmark.triangle.fill")
        case .nit: Label("Nit", systemImage: "lightbulb").foregroundStyle(.muted)
        }
    }
}

private func markdown(_ text: String) -> AttributedString {
    let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
    return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
}
