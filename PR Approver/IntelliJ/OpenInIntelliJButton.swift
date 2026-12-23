import PRApproverCore
import SwiftUI

/// Opens the pull request's code as a project in IntelliJ. Shows nothing when IntelliJ isn't installed.
struct OpenInIntelliJButton: View {
    let pr: PullRequest
    @Environment(PRWorktrees.self) private var worktrees

    private var isOpening: Bool { worktrees.opening.contains(pr.id) }

    var body: some View {
        if IntelliJ.isInstalled {
            Button(isOpening ? "Opening…" : "Open in IntelliJ", systemImage: "chevron.left.forwardslash.chevron.right") {
                Task { await worktrees.openInIntelliJ(pr) }
            }
            .disabled(isOpening)
        }
    }
}

extension View {
    /// Tells the user why a pull request couldn't be opened in IntelliJ.
    func intelliJFailureAlert(_ worktrees: PRWorktrees) -> some View {
        modifier(IntelliJFailureAlert(worktrees: worktrees))
    }
}

private struct IntelliJFailureAlert: ViewModifier {
    let worktrees: PRWorktrees
    @Environment(\.openSettings) private var openSettings

    private var isShown: Binding<Bool> {
        Binding {
            worktrees.failure != nil
        } set: {
            if !$0 { worktrees.failure = nil }
        }
    }

    func body(content: Content) -> some View {
        content.alert("Couldn’t Open the PR in IntelliJ", isPresented: isShown, presenting: worktrees.failure) { failure in
            if failure.isMissingClone {
                Button("Open Settings…") { openSettings() }
                Button("Cancel", role: .cancel) {}
            }
        } message: { failure in
            Text(failure.message)
        }
    }
}
