import SwiftUI

enum PRListKind {
    case dependabot, involved, approvedByMe

    var title: String {
        switch self {
        case .dependabot: "Dependabot-PR:er"
        case .involved: "Mina PR:er"
        case .approvedByMe: "Godkända av mig"
        }
    }
}

struct ContentView: View {
    @State private var model = ApprovalModel()
    @State private var listKind = PRListKind.dependabot
    @State private var isConfirmingApproveAll = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        content
            .frame(minWidth: 600, minHeight: 380)
            .navigationTitle("Version \(Bundle.main.installedVersion)")
            .toolbar { toolbar }
            .task { await model.refresh() }
            .confirmationDialog(
                "Godkänna alla \(model.prs.count) PR:er?",
                isPresented: $isConfirmingApproveAll
            ) {
                Button("Godkänn alla") { Task { await model.approveAll() } }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch listKind {
        case .dependabot:
            if model.prs.isEmpty {
                emptyState(nothingToShow: "Inga Dependabot-PR:er väntar på dig")
            } else {
                prList
            }
        case .involved:
            if model.involvedGroups.isEmpty {
                emptyState(nothingToShow: "Du är inte med i några andra öppna PR:er")
            } else {
                PRSectionList(sections: model.involvedGroups)
            }
        case .approvedByMe:
            if model.approvedByMe.isEmpty {
                emptyState(nothingToShow: "Du har inga aktiva godkännanden på omergade PR:er")
            } else {
                PRSectionList(sections: model.approvedByMe)
            }
        }
    }

    @ViewBuilder
    private func emptyState(nothingToShow: LocalizedStringKey) -> some View {
        if model.isLoading {
            ProgressView("Hämtar PR:er…")
        } else if let loadError = model.loadError {
            ContentUnavailableView {
                Label("Kunde inte hämta PR:er", systemImage: "exclamationmark.triangle")
            } description: {
                Text(loadError)
            } actions: {
                Button("Försök igen") { Task { await model.refresh() } }
            }
        } else {
            ContentUnavailableView(nothingToShow, systemImage: "checkmark.seal")
        }
    }

    private var prList: some View {
        List(selection: $model.selection) {
            ForEach(model.prsByRepository) { group in
                Section(group.title) {
                    ForEach(group.prs) { pr in
                        PRRow(
                            pr: pr,
                            isApproving: model.approving.contains(pr.id),
                            approvalError: model.approvalErrors[pr.id],
                            approve: { Task { await model.approve([pr.id]) } }
                        )
                    }
                }
            }
        }
        .contextMenu(forSelectionType: PullRequest.ID.self) { ids in
            Button("Godkänn") { Task { await model.approve(ids) } }
            Button("Öppna i webbläsaren") { open(ids) }
        } primaryAction: { ids in
            open(ids)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("Vy", selection: $listKind) {
                Text("Dependabot (\(model.prs.count))").tag(PRListKind.dependabot)
                Text("Mina PR:er (\(model.involvedGroups.prCount))").tag(PRListKind.involved)
                Text("Godkända av mig (\(model.approvedByMe.prCount))").tag(PRListKind.approvedByMe)
            }
            .pickerStyle(.segmented)
        }

        ToolbarItem {
            Button("Uppdatera", systemImage: "arrow.clockwise") {
                Task { await model.refresh() }
            }
            .keyboardShortcut("r")
            .disabled(model.isLoading)
        }

        if listKind == .dependabot {
            ToolbarItemGroup {
                Button("Godkänn markerade (\(model.selection.count))", systemImage: "checkmark") {
                    Task { await model.approve(model.selection) }
                }
                .disabled(model.selection.isEmpty)

                Button("Godkänn alla", systemImage: "checkmark.circle") {
                    isConfirmingApproveAll = true
                }
                .disabled(model.prs.isEmpty)
            }
        }
    }

    private func open(_ ids: Set<PullRequest.ID>) {
        model.prs.filter { ids.contains($0.id) }.forEach { openURL($0.url) }
    }
}

private struct PRRow: View {
    let pr: PullRequest
    let isApproving: Bool
    let approvalError: String?
    let approve: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(pr.title)
                    .lineLimit(2)
                HStack(spacing: 8) {
                    Text("#\(pr.number)")
                    Text(pr.createdAt, format: .relative(presentation: .named))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                ApproversLabel(approvers: pr.approvedBy)
                if let approvalError {
                    Label(approvalError, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            ChecksBadge(state: pr.checks)
            if isApproving {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 80)
            } else {
                Button("Godkänn", action: approve)
                    .frame(width: 80)
            }
        }
        .padding(.vertical, 4)
    }
}

struct ApproversLabel: View {
    let approvers: [String]

    var body: some View {
        if !approvers.isEmpty {
            Label("Godkänd av \(approvers.formatted(.list(type: .and)))", systemImage: "person.fill.checkmark")
                .font(.caption)
                .foregroundStyle(.blue)
        }
    }
}

struct ChecksBadge: View {
    let state: CheckState

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.caption)
            .foregroundStyle(color)
            .frame(width: 110, alignment: .leading)
    }

    private var title: String {
        switch state {
        case .success: "CI klar"
        case .pending: "Väntar"
        case .failure: "CI fallerar"
        case .none: "Inga checks"
        }
    }

    private var symbol: String {
        switch state {
        case .success: "checkmark.circle"
        case .pending: "clock"
        case .failure: "xmark.octagon"
        case .none: "minus.circle"
        }
    }

    private var color: Color {
        switch state {
        case .success: .blue
        case .pending, .none: .secondary
        case .failure: .orange
        }
    }
}

#Preview {
    ContentView()
}
