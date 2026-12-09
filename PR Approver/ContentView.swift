import SwiftUI

enum PRListKind: CaseIterable {
    case dependabot, involved

    var title: String {
        switch self {
        case .dependabot: "Dependabot"
        case .involved: "My PRs"
        }
    }
}

struct ContentView: View {
    @State private var model = ApprovalModel()
    @State private var listKind = PRListKind.dependabot
    @AppStorage("approvalFilter") private var approvalFilter = ApprovalFilter.notApproved
    @State private var isConfirmingApproveAll = false

    var body: some View {
        content
            .frame(minWidth: 600, minHeight: 380)
            .navigationTitle("Version \(Bundle.main.installedVersion)")
            .toolbar { toolbar }
            .task { await model.refresh() }
            .onChange(of: listKind) { model.selection = [] }
            .onChange(of: approvalFilter) { model.selection = [] }
            .confirmationDialog(
                "Approve all \(model.prs.count) PRs?",
                isPresented: $isConfirmingApproveAll
            ) {
                Button("Approve All") { Task { await model.approveAll() } }
            }
    }

    @ViewBuilder
    private var content: some View {
        let sections = model.sections(listKind, approvalFilter)
        if sections.isEmpty {
            emptyState(nothingToShow: nothingToShow)
        } else {
            PRSectionList(
                sections: sections,
                selection: $model.selection,
                approvals: listKind == .dependabot ? model : nil
            )
        }
    }

    private var nothingToShow: LocalizedStringKey {
        switch (listKind, approvalFilter) {
        case (.dependabot, .notApproved): "No Dependabot PRs are waiting for you"
        case (.dependabot, .approved): "You have no approvals on unmerged Dependabot PRs"
        case (.involved, .notApproved): "You’re not involved in any other open PRs"
        case (.involved, .approved): "You have no active approvals on unmerged PRs"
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
                ForEach(PRListKind.allCases, id: \.self) { list in
                    Text("\(list.title) (\(model.sections(list, approvalFilter).prCount))")
                }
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

        ToolbarItem {
            Picker("Show", selection: $approvalFilter) {
                ForEach(ApprovalFilter.allCases, id: \.self) { Text($0.title) }
            }
            .pickerStyle(.menu)
        }

        if listKind == .dependabot, approvalFilter == .notApproved {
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
