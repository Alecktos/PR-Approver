import PRApproverCore
import SwiftUI

/// The pull request's changed files, with a conversation with Claude about
/// picked lines, a file, the whole PR or the codebase.
struct ChangesWindow: View {
    static let id = "changes"

    let pr: PullRequest.ID?
    let model: PRList

    var body: some View {
        if let pr = pr.flatMap(model.pullRequest) {
            PRExplorer(pr: pr, chats: model.chats, review: model.reviews.reviews[pr.id])
                .navigationTitle(pr.title)
                .navigationSubtitle(pr.repository)
        } else if model.isLoading {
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
    let chats: PRChats
    let review: PRReview?
    @State private var changes = PRChanges()
    @State private var isChatShown = true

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
                pr: pr, chats: chats, review: review, subject: changes.subject,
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
        .frame(minWidth: 900, minHeight: 520)
        .task(id: pr.headCommit) { await changes.load(pr) }
    }

    @ViewBuilder
    private var sidebar: some View {
        if let files = changes.files {
            FileTree(files: files, selection: Binding { changes.selectedPath } set: { changes.select($0) })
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

    @ViewBuilder
    private var detail: some View {
        if let file = changes.selectedFile {
            FileDiff(file: file, pr: pr, selection: Binding { changes.lineSelection } set: { changes.select($0) }) {
                changes.scope = .file
            }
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
