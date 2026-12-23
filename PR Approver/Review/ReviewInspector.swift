import PRApproverCore
import SwiftUI

/// Shows Claude's review of the selected pull request.
struct ReviewInspector: View {
    let pr: PullRequest?

    var body: some View {
        if let pr {
            ScrollView {
                ReviewDetail(pr: pr)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .safeAreaInset(edge: .top, spacing: 0) { ReviewHeader(pr: pr) }
        } else {
            ContentUnavailableView(
                "No PR Selected",
                systemImage: "text.bubble",
                description: Text("Select a PR to see Claude’s review of it.")
            )
        }
    }
}

/// Names the pull request and keeps its actions in reach while the review scrolls under it.
private struct ReviewHeader: View {
    let pr: PullRequest
    @Environment(PRReviews.self) private var reviews
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(pr.title).font(.title3.weight(.semibold))
                    Text(pr.repository).foregroundStyle(.secondary)
                }
                .textSelection(.enabled)
                HStack(spacing: 8) { actions }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.roundedRectangle(radius: 10))
                    .labelStyle(.tile)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            Divider()
        }
        .background(.bar)
    }

    @ViewBuilder
    private var actions: some View {
        Button(reviews.reviews[pr.id] == nil ? "Review with Claude" : "Review Again", systemImage: "sparkles") {
            reviews.reviewAgain([pr])
        }
        .disabled(reviews.reviewing == pr.id || reviews.isQueued(pr.id))
        Button("Walk Through Code", systemImage: "map") {
            openWindow(id: WalkthroughWindow.id, value: pr.id)
        }
        Button("Show Diff", systemImage: "plus.forwardslash.minus") {
            openWindow(id: ChangesWindow.id, value: pr.id)
        }
        OpenInIntelliJButton(pr: pr)
    }
}

/// Puts the icon above the title and fills the space it's given, so buttons in a row share it equally.
private struct TileLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 4) {
            configuration.icon
                .font(.title3)
                .frame(height: 20)
            configuration.title
                .font(.caption)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension LabelStyle where Self == TileLabelStyle {
    fileprivate static var tile: TileLabelStyle { TileLabelStyle() }
}

private struct ReviewDetail: View {
    let pr: PullRequest
    @Environment(PRReviews.self) private var reviews
    @AppStorage(ContentLanguage.storageKey) private var language = ContentLanguage.app

    private var translation: TranslationID { TranslationID(pr: pr.id, language: language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            activity
            if let review = reviews.reviews[pr.id] {
                ContentLanguagePicker()
                TranslationStatus(
                    language: language,
                    isTranslating: reviews.translating.contains(translation),
                    activity: reviews.translationActivities[translation],
                    error: reviews.translationErrors[translation]
                ) {
                    Task { await reviews.translate(pr.id, to: language) }
                }
                ReviewContent(review: review.in(language) ?? review, pr: pr)
            }
        }
        .textSelection(.enabled)
        .task(id: translation) { await reviews.show(pr.id, in: language) }
    }

    @ViewBuilder
    private var activity: some View {
        if reviews.reviewing == pr.id {
            ActivityView(title: "Claude is reviewing this PR…", activity: reviews.activity)
        } else if reviews.isQueued(pr.id) {
            Label("Waiting for Claude’s review", systemImage: "clock")
        } else if let failure = reviews.failures[pr.id] {
            Label(failure.message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.attention)
            FinishedActivity(activity: failure.activity)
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
            FinishedActivity(activity: review.activity)
            Text(markdown(review.summary))
            if review.findings.isEmpty {
                Label("No findings", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.positive)
            }
            ForEach(review.findings.indices, id: \.self) { index in
                FindingView(
                    finding: review.findings[index],
                    review: review,
                    id: PRReviews.FindingID(pr: pr.id, index: index),
                    pr: pr
                )
            }
        }
    }
}

private struct FindingView: View {
    let finding: PRReview.Finding
    let review: PRReview
    let id: PRReviews.FindingID
    let pr: PullRequest
    @Environment(PRReviews.self) private var reviews

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    LevelLabel(level: finding.level)
                    Text(finding.categoryTitle).foregroundStyle(.secondary)
                }
                .font(.subheadline.weight(.medium))
                Text(finding.title).font(.headline)
                if let location = finding.location, let url = finding.url(in: pr) {
                    Link(location, destination: url)
                        .font(.caption.monospaced())
                }
                Text(markdown(finding.details))
                Text("\(Text("Fix:").bold()) \(markdown(finding.fix))")
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) { actions }
                    VStack(alignment: .leading, spacing: 6) { actions }
                }
                .padding(.top, 2)
                if let error = reviews.commentErrors[id] {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.attention)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }
}

extension FindingView {
    @ViewBuilder
    fileprivate var actions: some View {
        commentAction
        FixButton(finding: finding, index: id.index, review: review, pr: pr)
    }

    @ViewBuilder
    fileprivate var commentAction: some View {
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
                Task { await reviews.comment(on: id, of: pr, in: review.language) }
            }
        }
    }
}

private struct LevelLabel: View {
    let level: PRReview.Level

    var body: some View {
        switch level {
        case .blocking: Label(String(localized: level.title), systemImage: "xmark.octagon.fill").foregroundStyle(.attention)
        case .shouldFix: Label(String(localized: level.title), systemImage: "exclamationmark.triangle.fill")
        case .nit: Label(String(localized: level.title), systemImage: "lightbulb").foregroundStyle(.muted)
        }
    }
}
