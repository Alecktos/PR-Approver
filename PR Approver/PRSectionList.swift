import SwiftUI

/// Lists pull requests in sections. Rows offer Approve when given the model
/// that approves them and it is awaiting my approval, and show Claude's
/// review when given the reviews.
struct PRSectionList: View {
    let sections: [PRSection]
    @Binding var selection: Set<PullRequest.ID>
    var approvals: ApprovalModel?
    var reviews: PRReviews?
    @Environment(\.openURL) private var openURL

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
    let approvals: ApprovalModel?
    let reviews: PRReviews?

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(pr.isDraft ? "Draft: \(pr.title)" : pr.title)
                    .font(.body.weight(.medium))
                    .lineLimit(2)
                HStack(spacing: 8) {
                    Text("\(pr.repository) #\(pr.number)")
                    Text("by \(pr.author)")
                    Text(pr.createdAt, format: .relative(presentation: .named))
                }
                .foregroundStyle(OffSelectionColor(color: .muted))
                if !pr.approvedBy.isEmpty {
                    Label("Approved by \(pr.approvedBy.formatted(.list(type: .and)))", systemImage: "person.fill.checkmark")
                        .foregroundStyle(OffSelectionColor(color: .positive))
                }
                if let approvalError = approvals?.approvalErrors[pr.id] {
                    Label(approvalError, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(OffSelectionColor(color: .attention))
                }
                if let reviews {
                    ReviewStatusLabel(pr: pr, reviews: reviews)
                }
            }
            .font(.subheadline)
            Spacer()
            ReviewLabel(decision: pr.review)
                .frame(width: 140, alignment: .leading)
            ChecksLabel(state: pr.checks)
                .frame(width: 90, alignment: .leading)
            if let approvals {
                ApproveButton(pr: pr, approvals: approvals)
                    .frame(width: 80)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct ApproveButton: View {
    let pr: PullRequest
    let approvals: ApprovalModel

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
            reviewLabel("Claude is reviewing…", symbol: "ellipsis.bubble.fill", color: .muted)
        } else if reviews.isQueued(pr.id) {
            reviewLabel("Waiting for Claude’s review", symbol: "clock", color: .muted)
        } else if reviews.failures[pr.id] != nil {
            reviewLabel("Claude’s review failed", symbol: "exclamationmark.triangle.fill", color: .attention)
        } else if let review = reviews.reviews[pr.id] {
            let outdated = review.isOutdated(for: pr) ? " · earlier commit" : ""
            if review.count(.blocking) > 0 {
                reviewLabel("Claude: \(findingCounts(review))\(outdated)", symbol: "xmark.octagon.fill", color: .attention)
            } else if review.findings.isEmpty {
                reviewLabel("Claude: no findings\(outdated)", symbol: "checkmark.bubble.fill", color: .positive)
            } else {
                reviewLabel("Claude: \(findingCounts(review))\(outdated)", symbol: "text.bubble.fill", color: .muted)
            }
        }
    }

    private func findingCounts(_ review: PRReview) -> String {
        [
            (review.count(.blocking), "blocking", "blocking"),
            (review.count(.shouldFix), "should fix", "should fix"),
            (review.count(.nit), "nit", "nits"),
        ]
        .filter { $0.0 > 0 }
        .map { count, one, many in "\(count) \(count == 1 ? one : many)" }
        .joined(separator: " · ")
    }

    private func reviewLabel(_ title: String, symbol: String, color: Color) -> some View {
        Label(title, systemImage: symbol)
            .foregroundStyle(OffSelectionColor(color: color))
    }
}

private struct ReviewLabel: View {
    let decision: ReviewDecision

    var body: some View {
        switch decision {
        case .approved: statusLabel("Approved", symbol: "checkmark.seal.fill", color: .positive)
        case .changesRequested: statusLabel("Changes requested", symbol: "exclamationmark.bubble.fill", color: .attention)
        case .reviewRequired: statusLabel("Review required", symbol: "eye.fill", color: .muted)
        case .none: EmptyView()
        }
    }
}

private struct ChecksLabel: View {
    let state: CheckState

    var body: some View {
        switch state {
        case .success: statusLabel("CI passed", symbol: "checkmark.circle.fill", color: .positive)
        case .pending: statusLabel("Pending", symbol: "clock.fill", color: .muted)
        case .failure: statusLabel("CI failing", symbol: "xmark.octagon.fill", color: .attention)
        case .none: statusLabel("No checks", symbol: "minus.circle.fill", color: .muted)
        }
    }
}

private func statusLabel(_ title: LocalizedStringKey, symbol: String, color: Color) -> some View {
    Label(title, systemImage: symbol)
        .font(.subheadline.weight(.medium))
        .foregroundStyle(OffSelectionColor(color: color))
}

/// Colored text is unreadable on a selected row's accent background, so there
/// it takes the row's own text color instead.
private struct OffSelectionColor: ShapeStyle {
    let color: Color

    func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        environment.backgroundProminence == .increased ? AnyShapeStyle(.primary) : AnyShapeStyle(color)
    }
}
