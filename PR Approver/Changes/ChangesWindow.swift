import PRApproverCore
import SwiftUI

/// The pull request's changed files, with a conversation with Claude about
/// picked lines, a file, the whole PR or the codebase.
struct ChangesWindow: View {
    static let id = "changes"

    let pr: PullRequest.ID?
    @Environment(PRList.self) private var prList
    @Environment(PRReviews.self) private var reviews

    var body: some View {
        if let pr = pr.flatMap(prList.pullRequest) {
            PRExplorer(pr: pr, review: reviews.reviews[pr.id])
                .navigationTitle(pr.title)
                .navigationSubtitle(pr.repository)
        } else if prList.isLoadingFirstTime {
            ProgressView("Loading PRs…")
        } else {
            ContentUnavailableView(
                "PR Not Found",
                systemImage: "bubble.left.and.text.bubble.right",
                description: Text("The PR is no longer open.")
            )
        }
    }
}

private struct PRExplorer: View {
    let pr: PullRequest
    let review: PRReview?
    @State private var changes = PRChanges()
    @State private var isChatShown = true
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        @Bindable var changes = changes
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 220, ideal: 280, max: 420)
        } detail: {
            detail
        }
        .inspector(isPresented: $isChatShown) {
            ChatPanel(
                pr: pr, review: review, subject: changes.subject,
                scope: $changes.scope, choices: changes.scopeChoices, show: changes.show
            )
            .inspectorColumnWidth(min: 320, ideal: 420, max: 640)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Chat", systemImage: "sidebar.right") { isChatShown.toggle() }
                    .help("Show or hide the conversation with Claude")
            }
        }
        .searchable(text: $changes.searchText, placement: .toolbar, prompt: "Search Changes")
        .searchFocused($isSearchFocused)
        .onSubmit(of: .search) { changes.findNext() }
        .focusedSceneValue(\.find, findActions)
        .frame(minWidth: 900, minHeight: 520)
        .task(id: pr.headCommit) { await changes.load(pr) }
    }

    private var findActions: FindActions {
        var actions = FindActions { isSearchFocused = true }
        if !changes.searchMatches.isEmpty {
            actions.next = changes.findNext
            actions.previous = changes.findPrevious
        }
        return actions
    }

    @ViewBuilder
    private var sidebar: some View {
        if let files = changes.shownFiles, files.isEmpty, !changes.searchQuery.isEmpty {
            ContentUnavailableView.search(text: changes.searchText)
        } else if let files = changes.shownFiles {
            FileTree(
                files: files,
                header: header(showing: files),
                selection: Binding {
                    changes.selectedPath
                } set: {
                    changes.select($0)
                })
        } else if let loadError = changes.loadError {
            ContentUnavailableView {
                Label("Couldn’t Load the Changes", systemImage: "exclamationmark.triangle")
            } description: {
                Text(loadError)
            } actions: {
                Button("Try Again") { Task { await changes.load(pr) } }
            }
        } else {
            ProgressView()
        }
    }

    private func header(showing files: [ChangedFile]) -> Text {
        if changes.searchQuery.isEmpty { return Text("\(files.count) changed files") }
        let lines = changes.searchMatches.count
        return Text("\(lines) matching lines in \(files.count) files")
    }

    @ViewBuilder
    private var detail: some View {
        if let file = changes.selectedFile {
            FileDiff(
                file: file, pr: pr, search: changes.searchQuery,
                currentMatch: changes.currentMatch?.path == file.path ? changes.currentMatch?.line : nil,
                selection: Binding {
                    changes.lineSelection
                } set: {
                    changes.select($0)
                }
            )
            .id(file.path)
        } else {
            ContentUnavailableView(
                "Select a File",
                systemImage: "doc.text.magnifyingglass",
                description: Text("Pick a changed file to see its diff.")
            )
        }
    }
}
