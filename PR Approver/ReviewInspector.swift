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
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(pr.title).font(.title3.weight(.semibold))
                Text(pr.repository).foregroundStyle(.secondary)
            }
            activity
            if let review = reviews.reviews[pr.id] {
                ReviewContent(review: review, pr: pr, reviews: reviews)
            }
            HStack {
                Button(reviews.reviews[pr.id] == nil ? "Review with Claude" : "Review Again") {
                    reviews.reviewAgain([pr])
                }
                .disabled(reviews.reviewing == pr.id || reviews.isQueued(pr.id))
                Button("Walk Through Code", systemImage: "map") {
                    openWindow(id: WalkthroughWindow.id, value: pr.id)
                }
            }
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
            Label(failure.message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.attention)
        } else if reviews.reviews[pr.id] == nil {
            Text("Claude hasn’t reviewed this PR.").foregroundStyle(.secondary)
        }
    }
}

private struct ReviewContent: View {
    let review: PRReview
    let pr: PullRequest
    let reviews: PRReviews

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
            ForEach(review.findings.indices, id: \.self) { index in
                FindingView(
                    finding: review.findings[index],
                    id: PRReviews.FindingID(pr: pr.id, index: index),
                    pr: pr,
                    reviews: reviews
                )
            }
        }
    }
}

private struct FindingView: View {
    let finding: PRReview.Finding
    let id: PRReviews.FindingID
    let pr: PullRequest
    let reviews: PRReviews

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    LevelLabel(level: finding.level)
                    Text(finding.localizedCategory).foregroundStyle(.secondary)
                }
                .font(.subheadline.weight(.medium))
                Text(finding.title).font(.headline)
                if let location = finding.location, let url = finding.url(in: pr) {
                    Link(location, destination: url)
                        .font(.caption.monospaced())
                }
                Text(markdown(finding.details))
                Text("\(Text("Fix:").bold()) \(markdown(finding.fix))")
                commentAction
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }
}

private extension FindingView {
    @ViewBuilder
    var commentAction: some View {
        if let comment = finding.comment {
            Link(destination: comment) {
                Label("Added to Your Review on GitHub", systemImage: "checkmark.bubble.fill")
            }
        } else if reviews.commenting.contains(id) {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Commenting…")
            }
        } else {
            Button(finding.path == nil ? "Comment on PR" : "Comment on Line", systemImage: "text.bubble") {
                Task { await reviews.comment(on: id, of: pr) }
            }
            if let error = reviews.commentErrors[id] {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.attention)
            }
        }
    }
}

private struct LevelLabel: View {
    let level: PRReview.Level

    var body: some View {
        switch level {
        case .blocking: Label(level.title, systemImage: "xmark.octagon.fill").foregroundStyle(.attention)
        case .shouldFix: Label(level.title, systemImage: "exclamationmark.triangle.fill")
        case .nit: Label(level.title, systemImage: "lightbulb").foregroundStyle(.muted)
        }
    }
}

func markdown(_ text: String) -> AttributedString {
    let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
    return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
}
