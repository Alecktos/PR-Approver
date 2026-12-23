import PRApproverCore
import SwiftUI

/// Lists pull requests in sections. Rows offer Approve when a PR is awaiting
/// my approval, and show the state of Claude's review if there is one.
struct PRSectionList: View {
    let sections: [PRSection]
    @Binding var selection: Set<PullRequest.ID>
    @Environment(PRList.self) private var prList
    @Environment(PRReviews.self) private var reviews
    @Environment(\.openURL) private var openURL
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        List(selection: $selection) {
            ForEach(sections) { section in
                Section(section.title) {
                    ForEach(section.prs) { pr in
                        PRRow(pr: pr)
                    }
                }
            }
        }
        .contextMenu(forSelectionType: PullRequest.ID.self) { ids in
            let approvable = prList.approvable(pullRequests(ids))
            if !approvable.isEmpty {
                Button(approvable.count == 1 ? "Approve" : "Approve \(approvable.count) PRs") {
                    Task { await prList.approve(approvable) }
                }
            }
            Button("Review with Claude") { reviews.reviewAgain(pullRequests(ids)) }
            Button("Walk Through Code") { open(ids, in: WalkthroughWindow.id) }
            Button("Show Diff") { open(ids, in: ChangesWindow.id) }
            if ids.count == 1, let pr = pullRequests(ids).first {
                OpenInIntelliJButton(pr: pr)
            }
            Button("Open in Browser") { open(ids) }
        } primaryAction: { ids in
            open(ids)
        }
    }

    private func open(_ ids: Set<PullRequest.ID>) {
        for pr in pullRequests(ids) { openURL(pr.url) }
    }

    private func open(_ ids: Set<PullRequest.ID>, in window: String) {
        for id in ids { openWindow(id: window, value: id) }
    }

    private func pullRequests(_ ids: Set<PullRequest.ID>) -> [PullRequest] {
        sections.flatMap(\.prs).filter { ids.contains($0.id) }
    }
}

private struct PRRow: View {
    let pr: PullRequest
    @Environment(PRList.self) private var prList

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(pr.title)
                    .font(.headline)
                    .lineLimit(2)
                Text("\(pr.repository) · by \(Text(pr.author).bold()) · \(pr.createdAt, format: .relative(presentation: .named))")
                    .foregroundStyle(OffSelectionColor.muted)
                    .lineLimit(1)
                statuses
                if let approvalError = prList.approvalErrors[pr.id] {
                    Label(approvalError, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(OffSelectionColor(color: .attention))
                }
            }
            .font(.subheadline)
            Spacer(minLength: 16)
            ReviewLabel(decision: pr.review)
                .frame(width: 140, alignment: .leading)
            ChecksLabel(state: pr.checks)
                .frame(width: 120, alignment: .leading)
            ApproveButton(pr: pr)
                .frame(width: 80)
        }
        .padding(.vertical, 6)
    }

    private var statuses: some View {
        HStack(spacing: 16) {
            if pr.isDraft {
                Label("Draft", systemImage: "pencil.circle.fill")
                    .foregroundStyle(OffSelectionColor.muted)
            }
            if !pr.approvedBy.isEmpty {
                Label("Approved by \(pr.approvedBy.formatted(.list(type: .and)))", systemImage: "person.fill.checkmark")
                    .foregroundStyle(OffSelectionColor(color: .positive))
            }
            ReviewStatusLabel(pr: pr)
        }
        .lineLimit(1)
    }
}

private struct ApproveButton: View {
    let pr: PullRequest
    @Environment(PRList.self) private var prList

    var body: some View {
        if prList.approving.contains(pr.id) {
            ProgressView()
                .controlSize(.small)
        } else if prList.isAwaitingMyApproval(pr) {
            Button("Approve") { Task { await prList.approve([pr]) } }
                .buttonStyle(.borderedProminent)
                .disabled(!prList.canApprove(pr))
                .help(obstacle)
        } else {
            Color.clear.frame(height: 0)
        }
    }

    private var obstacle: LocalizedStringKey {
        if pr.checks == .failure {
            "CI is failing, so the PR can’t be approved."
        } else if pr.awaitsRequestedChanges {
            "You’ve requested changes, and nothing has happened on the PR since."
        } else {
            ""
        }
    }
}

private struct ReviewStatusLabel: View {
    let pr: PullRequest
    @Environment(PRReviews.self) private var reviews

    var body: some View {
        if reviews.reviewing == pr.id {
            reviewLabel(String(localized: "Claude is reviewing…"), symbol: "ellipsis.bubble.fill", style: .muted)
        } else if reviews.isQueued(pr.id) {
            reviewLabel(String(localized: "Waiting for Claude’s review"), symbol: "clock", style: .muted)
        } else if reviews.failures[pr.id] != nil {
            reviewLabel(
                String(localized: "Claude’s review failed"), symbol: "exclamationmark.triangle.fill",
                style: OffSelectionColor(color: .attention))
        } else if let review = reviews.reviews[pr.id] {
            let outdated = review.isOutdated(for: pr) ? String(localized: " · earlier commit") : ""
            if review.count(.blocking) > 0 {
                reviewLabel(
                    String(localized: "Claude: \(findingCounts(review))\(outdated)"), symbol: "xmark.octagon.fill",
                    style: OffSelectionColor(color: .attention))
            } else if review.findings.isEmpty {
                reviewLabel(
                    String(localized: "Claude: no findings\(outdated)"), symbol: "checkmark.bubble.fill",
                    style: OffSelectionColor(color: .positive))
            } else {
                reviewLabel(String(localized: "Claude: \(findingCounts(review))\(outdated)"), symbol: "text.bubble.fill", style: .muted)
            }
        }
    }

    private func findingCounts(_ review: PRReview) -> String {
        [
            (review.count(.blocking), { String(localized: "\($0) blocking") }),
            (review.count(.shouldFix), { String(localized: "\($0) should fix") }),
            (review.count(.nit), { String(localized: "\($0) nits") }),
        ]
        .filter { count, _ in count > 0 }
        .map { count, describe in describe(count) }
        .joined(separator: " · ")
    }

    private func reviewLabel(_ title: String, symbol: String, style: OffSelectionColor) -> some View {
        Label(title, systemImage: symbol)
            .foregroundStyle(style)
    }
}

private struct ReviewLabel: View {
    let decision: ReviewDecision

    var body: some View {
        switch decision {
        case .approved: statusLabel("Approved", symbol: "checkmark.seal.fill", style: OffSelectionColor(color: .positive))
        case .changesRequested:
            statusLabel("Changes requested", symbol: "exclamationmark.bubble.fill", style: OffSelectionColor(color: .attention))
        case .reviewRequired: statusLabel("Review required", symbol: "eye.fill", style: .muted)
        case .none: EmptyView()
        }
    }
}

private struct ChecksLabel: View {
    let state: CheckState

    var body: some View {
        switch state {
        case .success: statusLabel("CI passed", symbol: "checkmark.circle.fill", style: OffSelectionColor(color: .positive))
        case .pending: statusLabel("Pending", symbol: "clock.fill", style: .muted)
        case .failure: statusLabel("CI failing", symbol: "xmark.octagon.fill", style: OffSelectionColor(color: .attention))
        case .none: statusLabel("No checks", symbol: "minus.circle.fill", style: .muted)
        }
    }
}

private func statusLabel(_ title: LocalizedStringKey, symbol: String, style: OffSelectionColor) -> some View {
    Label(title, systemImage: symbol)
        .font(.subheadline)
        .foregroundStyle(style)
}

/// Colored text is unreadable on a selected row's accent background, so there
/// it takes the row's own text color instead, keeping muted text a level below.
private nonisolated struct OffSelectionColor: ShapeStyle {
    let color: Color
    var whenSelected: HierarchicalShapeStyle = .primary

    @MainActor static let muted = OffSelectionColor(color: .muted, whenSelected: .secondary)

    func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        environment.backgroundProminence == .increased ? AnyShapeStyle(whenSelected) : AnyShapeStyle(color)
    }
}
