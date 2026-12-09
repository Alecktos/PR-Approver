import SwiftUI

enum PRListKind {
    case dependabot, involved, approvedByMe

    var title: String {
        switch self {
        case .dependabot: "Dependabot PRs"
        case .involved: "My PRs"
        case .approvedByMe: "Approved by Me"
        }
    }
}

struct ContentView: View {
    @State private var model = ApprovalModel()
    @State private var listKind = PRListKind.dependabot
    @State private var isConfirmingApproveAll = false

    var body: some View {
        content
            .frame(minWidth: 600, minHeight: 380)
            .navigationTitle("Version \(Bundle.main.installedVersion)")
            .toolbar { toolbar }
            .task { await model.refresh() }
            .onChange(of: listKind) { model.selection = [] }
            .confirmationDialog(
                "Approve all \(model.prs.count) PRs?",
                isPresented: $isConfirmingApproveAll
            ) {
                Button("Approve All") { Task { await model.approveAll() } }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch listKind {
        case .dependabot:
            if model.dependabotSections.isEmpty {
                emptyState(nothingToShow: "No Dependabot PRs are waiting for you")
            } else {
                PRSectionList(sections: model.dependabotSections, selection: $model.selection, approvals: model)
            }
        case .involved:
            if model.involvedGroups.isEmpty {
                emptyState(nothingToShow: "You’re not involved in any other open PRs")
            } else {
                PRSectionList(sections: model.involvedGroups, selection: $model.selection)
            }
        case .approvedByMe:
            if model.approvedByMe.isEmpty {
                emptyState(nothingToShow: "You have no active approvals on unmerged PRs")
            } else {
                PRSectionList(sections: model.approvedByMe, selection: $model.selection)
            }
        }
    }

    @ViewBuilder
    private func emptyState(nothingToShow: LocalizedStringKey) -> some View {
        if model.isLoading {
            ProgressView("Loading PRs…")
        } else if let loadError = model.loadError {
            ContentUnavailableView {
                Label("Couldn’t Load PRs", systemImage: "exclamationmark.triangle")
            } description: {
                Text(loadError)
            } actions: {
                Button("Try Again") { Task { await model.refresh() } }
            }
        } else {
            ContentUnavailableView(nothingToShow, systemImage: "checkmark.seal")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("View", selection: $listKind) {
                Text("Dependabot (\(model.prs.count))").tag(PRListKind.dependabot)
                Text("My PRs (\(model.involvedGroups.prCount))").tag(PRListKind.involved)
                Text("Approved by Me (\(model.approvedByMe.prCount))").tag(PRListKind.approvedByMe)
            }
            .pickerStyle(.segmented)
        }

        ToolbarItem {
            Button("Refresh", systemImage: "arrow.clockwise") {
                Task { await model.refresh() }
            }
            .keyboardShortcut("r")
            .disabled(model.isLoading)
        }

        if listKind == .dependabot {
            ToolbarItemGroup {
                Button("Approve Selected (\(model.selectionAwaitingApproval.count))", systemImage: "checkmark") {
                    Task { await model.approve(model.selectionAwaitingApproval) }
                }
                .disabled(model.selectionAwaitingApproval.isEmpty)

                Button("Approve All", systemImage: "checkmark.circle") {
                    isConfirmingApproveAll = true
                }
                .disabled(model.prs.isEmpty)
            }
        }
    }
}

#Preview {
    ContentView()
}
