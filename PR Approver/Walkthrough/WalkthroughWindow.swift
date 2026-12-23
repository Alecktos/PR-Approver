import PRApproverCore
import SwiftUI

/// Claude's story of a pull request's changes, told one flow through the code at a time.
struct WalkthroughWindow: View {
    static let id = "walkthrough"

    let pr: PullRequest.ID?
    @Environment(PRList.self) private var prList

    var body: some View {
        if let pr = pr.flatMap(prList.pullRequest) {
            WalkthroughLoader(pr: pr)
                .navigationTitle(pr.title)
                .navigationSubtitle(pr.repository)
        } else if prList.isLoadingFirstTime {
            ProgressView("Loading PRs…")
        } else {
            ContentUnavailableView(
                "PR Not Found",
                systemImage: "map",
                description: Text("The PR is no longer open.")
            )
        }
    }
}

private struct WalkthroughLoader: View {
    let pr: PullRequest
    @Environment(PRWalkthroughs.self) private var walkthroughs
    @AppStorage(ContentLanguage.storageKey) private var language = ContentLanguage.app

    private var translation: TranslationID { TranslationID(pr: pr.id, language: language) }

    var body: some View {
        Group {
            if let walkthrough = walkthroughs.walkthroughs[pr.id] {
                WalkthroughTour(walkthrough: walkthrough.in(language) ?? walkthrough, pr: pr)
                    .id(walkthrough.date)
                    .safeAreaInset(edge: .top, spacing: 0) { translationBar }
            } else if walkthroughs.making.contains(pr.id) {
                PlanningRoute(activity: walkthroughs.activities[pr.id])
            } else if let failure = walkthroughs.failures[pr.id] {
                ContentUnavailableView {
                    Label("Couldn’t Make a Walkthrough", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(failure.message)
                } actions: {
                    Button("Try Again") { walkthroughs.make(pr) }
                    FinishedActivity(activity: failure.activity)
                        .frame(maxWidth: 620)
                }
            } else {
                Color.clear
            }
        }
        .frame(minWidth: 820, minHeight: 520)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                ContentLanguagePicker()
            }
        }
        .onAppear {
            if walkthroughs.walkthroughs[pr.id] == nil, walkthroughs.failures[pr.id] == nil {
                walkthroughs.make(pr)
            }
        }
        .task(id: translation) { await walkthroughs.show(pr.id, in: language) }
    }

    @ViewBuilder
    private var translationBar: some View {
        if walkthroughs.translating.contains(translation) || walkthroughs.translationErrors[translation] != nil {
            VStack(spacing: 0) {
                TranslationStatus(
                    language: language,
                    isTranslating: walkthroughs.translating.contains(translation),
                    activity: walkthroughs.translationActivities[translation],
                    error: walkthroughs.translationErrors[translation]
                ) {
                    Task { await walkthroughs.translate(pr.id, to: language) }
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                Divider()
            }
            .background(.bar)
        }
    }
}

private struct PlanningRoute: View {
    let activity: ClaudeActivity?

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
                .symbolEffect(.pulse)
            Text("It reads the changes and traces, step by step, what happens when the code runs. This usually takes a minute or two.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            ActivityView(title: "Claude is following the flows through the PR…", activity: activity, maxHeight: 360)
                .fixedSize(horizontal: activity == nil, vertical: false)
                .frame(maxWidth: 620)
        }
        .padding()
    }
}
