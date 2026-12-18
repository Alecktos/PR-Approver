import PRApproverCore
import SwiftUI

enum PRListKind: CaseIterable {
    case dependabot, involved

    var title: String {
        switch self {
        case .dependabot: String(localized: "Dependabot")
        case .involved: String(localized: "My PRs")
        }
    }
}

struct ContentView: View {
    @Environment(PRList.self) private var prList
    @Environment(\.openWindow) private var openWindow
    @State private var listKind = PRListKind.dependabot
    @AppStorage("approvalFilter") private var approvalFilter = ApprovalFilter.notApproved
    @AppStorage("showsReview") private var showsReview = true
    @State private var isConfirmingApproveAll = false
    @State private var searchText = ""
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        content
            .frame(minWidth: 600, minHeight: 380)
            .navigationTitle("Version \(Bundle.main.installedVersion)")
            .inspector(isPresented: isReviewShown) {
                ReviewInspector(pr: selectedPR)
                    .inspectorColumnWidth(min: 280, ideal: 360, max: 560)
            }
            .toolbar { toolbar }
            .searchable(text: $searchText, placement: .toolbar, prompt: "Search PRs")
            .searchFocused($isSearchFocused)
            .focusedSceneValue(\.find, FindActions { isSearchFocused = true })
            .onAppear { prList.startAutoRefresh() }
            .task { await showDemo() }
            .onChange(of: listKind) { prList.selection = [] }
            .onChange(of: approvalFilter) { prList.selection = [] }
            .confirmationDialog(
                "Approve all \(prList.approvableDependabotPRs.count) PRs?",
                isPresented: $isConfirmingApproveAll
            ) {
                Button("Approve All") { Task { await prList.approve(prList.approvableDependabotPRs) } }
            } message: {
                if prList.approvableDependabotPRs.count < prList.prs.count {
                    Text("PRs with failing CI are left out.")
                }
            }
    }

    private func showDemo() async {
        guard let screen = Demo.screen, let featured = Demo.featuredPR else { return }
        await prList.refresh()
        listKind = screen == .dependabot ? .dependabot : .involved
        try? await Task.sleep(for: .milliseconds(300))
        prList.selection = screen == .dependabot ? [] : [featured]
        switch screen {
        case .walkthrough: openWindow(id: WalkthroughWindow.id, value: featured)
        case .changes: openWindow(id: ChangesWindow.id, value: featured)
        case .dependabot, .review: break
        }
        try? await Task.sleep(for: .milliseconds(500))
        Demo.arrangeWindows()
    }

    @ViewBuilder
    private var content: some View {
        @Bindable var prList = prList
        let sections = shownSections
        if sections.isEmpty, !SearchQuery(searchText).isEmpty, !prList.sections(listKind, approvalFilter).isEmpty {
            ContentUnavailableView.search(text: searchText)
        } else if sections.isEmpty {
            emptyState(nothingToShow: nothingToShow)
        } else {
            PRSectionList(sections: sections, selection: $prList.selection, showsReviews: listKind == .involved)
        }
    }

    private var shownSections: [PRSection] {
        prList.sections(listKind, approvalFilter).matching(SearchQuery(searchText))
    }

    private var isReviewShown: Binding<Bool> {
        Binding {
            showsReview && listKind == .involved
        } set: {
            showsReview = $0
        }
    }

    private var selectedPR: PullRequest? {
        guard prList.selection.count == 1, let id = prList.selection.first else { return nil }
        return shownSections.flatMap(\.prs).first { $0.id == id }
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
        if prList.isLoading {
            ProgressView("Loading PRs…")
        } else if let loadError = prList.loadError {
            ContentUnavailableView {
                Label("Couldn’t Load PRs", systemImage: "exclamationmark.triangle")
            } description: {
                Text(loadError)
            } actions: {
                Button("Try Again") { Task { await prList.refresh() } }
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
                    Text("\(list.title) (\(prList.sections(list, approvalFilter).prCount))")
                }
            }
            .pickerStyle(.segmented)
        }

        ToolbarItem {
            Button("Refresh", systemImage: "arrow.clockwise") {
                Task { await prList.refresh() }
            }
            .keyboardShortcut("r")
            .disabled(prList.isLoading)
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
            ToolbarItem {
                Button("Approve All", systemImage: "checkmark.circle") {
                    isConfirmingApproveAll = true
                }
                .disabled(prList.approvableDependabotPRs.isEmpty)
            }
        }
    }
}

#Preview {
    ContentView()
        .environment(models: PRList())
}
