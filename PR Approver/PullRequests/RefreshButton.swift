import SwiftUI

/// The menu item that fetches the PRs right away instead of at the next automatic refresh.
struct RefreshButton: View {
    let prList: PRList

    var body: some View {
        Button("Refresh") { Task { await prList.refresh() } }
            .keyboardShortcut("r")
            .disabled(prList.isLoading)
    }
}
