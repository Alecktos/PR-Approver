import SwiftUI

struct InvolvedPRList: View {
    let groups: [InvolvementGroup]
    @State private var selection: Set<PullRequest.ID> = []
    @Environment(\.openURL) private var openURL

    var body: some View {
        List(selection: $selection) {
            ForEach(groups) { group in
                Section(group.involvement.title) {
                    ForEach(group.prs) { pr in
                        InvolvedPRRow(pr: pr)
                    }
                }
            }
        }
        .contextMenu(forSelectionType: PullRequest.ID.self) { ids in
            Button("Öppna i webbläsaren") { open(ids) }
        } primaryAction: { ids in
            open(ids)
        }
    }

    private func open(_ ids: Set<PullRequest.ID>) {
        groups.flatMap(\.prs).filter { ids.contains($0.id) }.forEach { openURL($0.url) }
    }
}

private struct InvolvedPRRow: View {
    let pr: PullRequest

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if pr.isDraft {
                        DraftTag()
                    }
                    Text(pr.title)
                        .lineLimit(2)
                }
                HStack(spacing: 8) {
                    Text("\(pr.repository) #\(pr.number)")
                    Text("av \(pr.author)")
                    Text(pr.createdAt, format: .relative(presentation: .named))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                ApproversLabel(approvers: pr.approvedBy)
            }
            Spacer()
            ReviewBadge(decision: pr.review)
            ChecksBadge(state: pr.checks)
        }
        .padding(.vertical, 4)
    }
}

private struct DraftTag: View {
    var body: some View {
        Text("Utkast")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(.quaternary, in: Capsule())
    }
}

private struct ReviewBadge: View {
    let decision: ReviewDecision

    var body: some View {
        Group {
            if let title, let symbol {
                Label(title, systemImage: symbol)
                    .foregroundStyle(color)
            }
        }
        .font(.caption)
        .frame(width: 150, alignment: .leading)
    }

    private var title: String? {
        switch decision {
        case .approved: "Godkänd"
        case .changesRequested: "Ändringar begärda"
        case .reviewRequired: "Väntar på granskning"
        case .none: nil
        }
    }

    private var symbol: String? {
        switch decision {
        case .approved: "checkmark.seal"
        case .changesRequested: "exclamationmark.bubble"
        case .reviewRequired: "eye"
        case .none: nil
        }
    }

    private var color: Color {
        switch decision {
        case .approved: .blue
        case .changesRequested: .orange
        case .reviewRequired, .none: .secondary
        }
    }
}
