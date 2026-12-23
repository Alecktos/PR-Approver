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
    /// Whether the search field is in the toolbar, in place of the Search button.
    @State private var isSearchShown = false
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        searchableContent
            .frame(minWidth: 600, minHeight: 380)
            .navigationTitle("Version \(Bundle.main.installedVersion)")
            .navigationSubtitle(syncStatus)
            .inspector(isPresented: isReviewShown) {
                ReviewInspector(pr: selectedPR)
                    .inspectorColumnWidth(min: 280, ideal: 360, max: 560)
            }
            .toolbar { toolbar }
            .focusedSceneValue(\.find, FindActions(start: showSearch))
            .onChange(of: isSearchShown) { isSearchFocused = isSearchShown }
            .onChange(of: isSearchFocused) { hideSearchWhenDone() }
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
        case .fix:
            if let fix = prList.fixes.fixes.keys.first { openWindow(id: FixWindow.id, value: fix) }
        case .dependabot, .review: break
        }
        try? await Task.sleep(for: .milliseconds(500))
        Demo.arrangeWindows()
    }

    /// The list, with the search field in the toolbar only while the developer searches.
    @ViewBuilder
    private var searchableContent: some View {
        if isSearchShown {
            content
                .searchable(text: $searchText, placement: .toolbar, prompt: "Search PRs")
                .searchFocused($isSearchFocused)
        } else {
            content
        }
    }

    /// Shows the search field and puts the cursor in it, which can only happen
    /// once the field is in the toolbar.
    private func showSearch() {
        if isSearchShown {
            isSearchFocused = true
        } else {
            isSearchShown = true
        }
    }

    /// Puts the Search button back once the field is left with nothing typed,
    /// so the list is never filtered by a query that isn't showing.
    private func hideSearchWhenDone() {
        if !isSearchFocused, searchText.isEmpty { isSearchShown = false }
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

    private var syncStatus: String {
        let lastSynced = prList.lastSynced.map { date in
            date.formatted(date: Calendar.current.isDateInToday(date) ? .omitted : .abbreviated, time: .shortened)
        }
        return switch (prList.isLoading, prList.loadError, lastSynced) {
        case (true, _, _): String(localized: "Syncing…")
        case (false, .some, let lastSynced?): String(localized: "Sync failed · last \(lastSynced)")
        case (false, .some, nil): String(localized: "Sync failed")
        case (false, nil, let lastSynced?): String(localized: "Synced \(lastSynced)")
        case (false, nil, nil): ""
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
        if prList.isLoadingFirstTime {
            ProgressView("Loading PRs…")
        } else if let loadError = prList.loadError {
            ContentUnavailableView {
                Label("Couldn’t Load PRs", systemImage: "exclamationmark.triangle")
            } description: {
                Text(loadError)
            } actions: {
                Button("Try Again") { Task { await prList.refresh() } }
                    .disabled(prList.isLoading)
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

        if !isSearchShown {
            ToolbarItem {
                Button("Search", systemImage: "magnifyingglass", action: showSearch)
                    .help("Search the PRs by title, repository or author")
            }
        }
    }
}

#Preview {
    ContentView()
        .environment(models: PRList())
}
