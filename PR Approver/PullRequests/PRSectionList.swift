import PRApproverCore
import SwiftUI

/// Lists pull requests in sections. Rows offer Approve when given the model
/// that approves them and it is awaiting my approval, and show Claude's
/// review when given the reviews.
struct PRSectionList: View {
    let sections: [PRSection]
    @Binding var selection: Set<PullRequest.ID>
    var approvals: PRList?
    var reviews: PRReviews?
    @Environment(\.openURL) private var openURL
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        List(selection: $selection) {
            ForEach(sections) { section in
                Section(section.title) {
                    ForEach(section.prs) { pr in
                        PRRow(pr: pr, approvals: approvals, reviews: reviews)
                    }
                }
            }
        }
        .contextMenu(forSelectionType: PullRequest.ID.self) { ids in
            if let approvals {
                let approvable = approvals.approvable(pullRequests(ids))
                if !approvable.isEmpty {
                    Button(approvable.count == 1 ? "Approve" : "Approve \(approvable.count) PRs") {
                        Task { await approvals.approve(approvable) }
                    }
                }
            }
            if let reviews {
                Button("Review with Claude") { reviews.reviewAgain(pullRequests(ids)) }
            }
            Button("Walk Through Code") { ids.forEach { openWindow(id: WalkthroughWindow.id, value: $0) } }
            Button("Explore Changes") { ids.forEach { openWindow(id: ChangesWindow.id, value: $0) } }
            Button("Open in Browser") { open(ids) }
        } primaryAction: { ids in
            open(ids)
        }
    }

    private func open(_ ids: Set<PullRequest.ID>) {
        pullRequests(ids).forEach { openURL($0.url) }
    }

    private func pullRequests(_ ids: Set<PullRequest.ID>) -> [PullRequest] {
        sections.flatMap(\.prs).filter { ids.contains($0.id) }
    }
}

private struct PRRow: View {
    let pr: PullRequest
    let approvals: PRList?
    let reviews: PRReviews?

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
                if let approvalError = approvals?.approvalErrors[pr.id] {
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
            if let approvals {
                ApproveButton(pr: pr, approvals: approvals)
                    .frame(width: 80)
            }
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
            if let reviews {
                ReviewStatusLabel(pr: pr, reviews: reviews)
            }
        }
        .lineLimit(1)
    }
}

private struct ApproveButton: View {
    let pr: PullRequest
    let approvals: PRList

    var body: some View {
        if approvals.approving.contains(pr.id) {
            ProgressView()
                .controlSize(.small)
        } else if approvals.isAwaitingMyApproval(pr) {
            Button("Approve") { Task { await approvals.approve([pr]) } }
                .buttonStyle(.borderedProminent)
                .disabled(!approvals.canApprove(pr))
                .help(pr.checks == .failure ? "CI is failing, so the PR can’t be approved." : "")
        } else {
            Color.clear.frame(height: 0)
        }
    }
}

private struct ReviewStatusLabel: View {
    let pr: PullRequest
    let reviews: PRReviews

    var body: some View {
        if reviews.reviewing == pr.id {
            reviewLabel(String(localized: "Claude is reviewing…"), symbol: "ellipsis.bubble.fill", style: .muted)
        } else if reviews.isQueued(pr.id) {
            reviewLabel(String(localized: "Waiting for Claude’s review"), symbol: "clock", style: .muted)
        } else if reviews.failures[pr.id] != nil {
            reviewLabel(String(localized: "Claude’s review failed"), symbol: "exclamationmark.triangle.fill", style: OffSelectionColor(color: .attention))
        } else if let review = reviews.reviews[pr.id] {
            let outdated = review.isOutdated(for: pr) ? String(localized: " · earlier commit") : ""
            if review.count(.blocking) > 0 {
                reviewLabel(String(localized: "Claude: \(findingCounts(review))\(outdated)"), symbol: "xmark.octagon.fill", style: OffSelectionColor(color: .attention))
            } else if review.findings.isEmpty {
                reviewLabel(String(localized: "Claude: no findings\(outdated)"), symbol: "checkmark.bubble.fill", style: OffSelectionColor(color: .positive))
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
        case .changesRequested: statusLabel("Changes requested", symbol: "exclamationmark.bubble.fill", style: OffSelectionColor(color: .attention))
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
private struct OffSelectionColor: ShapeStyle {
    let color: Color
    var whenSelected: HierarchicalShapeStyle = .primary

    static let muted = OffSelectionColor(color: .muted, whenSelected: .secondary)

    func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        environment.backgroundProminence == .increased ? AnyShapeStyle(whenSelected) : AnyShapeStyle(color)
    }
}
