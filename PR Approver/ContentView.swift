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
    @State private var model: ApprovalModel
    @State private var listKind = PRListKind.dependabot
    @AppStorage("approvalFilter") private var approvalFilter = ApprovalFilter.notApproved
    @AppStorage("showsReview") private var showsReview = true
    @State private var isConfirmingApproveAll = false

    init(reviews: PRReviews) {
        _model = State(initialValue: ApprovalModel(reviews: reviews))
    }

    var body: some View {
        content
            .frame(minWidth: 600, minHeight: 380)
            .navigationTitle("Version \(Bundle.main.installedVersion)")
            .inspector(isPresented: isReviewShown) {
                ReviewInspector(pr: selectedPR, reviews: model.reviews)
                    .inspectorColumnWidth(min: 280, ideal: 360, max: 560)
            }
            .toolbar { toolbar }
            .task { await model.refresh() }
            .onChange(of: listKind) { model.selection = [] }
            .onChange(of: approvalFilter) { model.selection = [] }
            .confirmationDialog(
                "Approve all \(model.approvableDependabotPRs.count) PRs?",
                isPresented: $isConfirmingApproveAll
            ) {
                Button("Approve All") { Task { await model.approve(model.approvableDependabotPRs) } }
            } message: {
                if model.approvableDependabotPRs.count < model.prs.count {
                    Text("PRs with failing CI are left out.")
                }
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
                approvals: model,
                reviews: listKind == .involved ? model.reviews : nil
            )
        }
    }

    private var isReviewShown: Binding<Bool> {
        Binding {
            showsReview && listKind == .involved
        } set: {
            showsReview = $0
        }
    }

    private var selectedPR: PullRequest? {
        guard model.selection.count == 1, let id = model.selection.first else { return nil }
        return model.sections(listKind, approvalFilter).flatMap(\.prs).first { $0.id == id }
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

        if listKind == .involved {
            ToolbarItem {
                Toggle("Claude Review", systemImage: "sidebar.trailing", isOn: $showsReview)
            }
        }

        ToolbarItem {
            Picker("Show", selection: $approvalFilter) {
                ForEach(ApprovalFilter.allCases, id: \.self) { Text($0.title) }
            }
            .pickerStyle(.menu)
        }

        if listKind == .dependabot, approvalFilter == .notApproved {
            ToolbarItemGroup {
                Button("Approve Selected (\(model.selectedApprovableDependabotPRs.count))", systemImage: "checkmark") {
                    Task { await model.approve(model.selectedApprovableDependabotPRs) }
                }
                .disabled(model.selectedApprovableDependabotPRs.isEmpty)

                Button("Approve All", systemImage: "checkmark.circle") {
                    isConfirmingApproveAll = true
                }
                .disabled(model.approvableDependabotPRs.isEmpty)
            }
        }
    }
}

#Preview {
    ContentView(reviews: PRReviews())
}
