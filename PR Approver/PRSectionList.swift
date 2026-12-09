import SwiftUI

/// Lists pull requests in sections. Rows offer Approve when given the model
/// that approves them and it is awaiting their approval.
struct PRSectionList: View {
    let sections: [PRSection]
    @Binding var selection: Set<PullRequest.ID>
    var approvals: ApprovalModel?
    @Environment(\.openURL) private var openURL

    var body: some View {
        List(selection: $selection) {
            ForEach(sections) { section in
                Section(section.title) {
                    ForEach(section.prs) { pr in
                        PRRow(pr: pr, approvals: approvals)
                    }
                }
            }
        }
        .contextMenu(forSelectionType: PullRequest.ID.self) { ids in
            if let approvals, ids.contains(where: approvals.isAwaitingApproval) {
                Button("Approve") { Task { await approvals.approve(ids) } }
            }
            Button("Open in Browser") { open(ids) }
        } primaryAction: { ids in
            open(ids)
        }
    }

    private func open(_ ids: Set<PullRequest.ID>) {
        sections.flatMap(\.prs).filter { ids.contains($0.id) }.forEach { openURL($0.url) }
    }
}

private struct PRRow: View {
    let pr: PullRequest
    let approvals: ApprovalModel?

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
        } else if approvals.isAwaitingApproval(pr.id) {
            Button("Approve") { Task { await approvals.approve([pr.id]) } }
                .buttonStyle(.borderedProminent)
        } else {
            Color.clear.frame(height: 0)
        }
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
