import SwiftUI

/// Shows how many worktrees the app has, and when it last removed those it no longer needs.
struct WorktreeSettings: View {
    @Environment(WorktreeCleaner.self) private var cleaner
    @State private var count = WorktreeCleaner.Count.current

    private static let recountInterval = Duration.seconds(2)

    var body: some View {
        Section {
            LabeledContent("Worktrees Now") {
                VStack(alignment: .trailing) {
                    Text(count.total, format: .number)
                    if count.total > 0 {
                        Text("IntelliJ: \(count.intelliJ) · Temporary: \(count.temporary)")
                            .font(.caption)
                    }
                }
            }
            LabeledContent("Last Cleaned") {
                if let run = cleaner.lastRun {
                    Text("\(run.date.formattedAsRecent) · \(run.removed) removed")
                } else {
                    Text("Not yet")
                }
            }
            LabeledContent("Removed in Total") {
                Text(cleaner.lastRun?.totalRemoved ?? 0, format: .number)
            }
            if let failure = cleaner.lastRun?.failure {
                Label("Some worktrees couldn’t be checked: \(failure)", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.attention)
            }
        } header: {
            Text("Worktrees")
        } footer: {
            Text(
                "Every 10 minutes, the app removes the temporary worktrees it’s done with, and moves those opened in IntelliJ to the Trash once their PR is closed. Worktrees with changes of yours are kept."
            )
            .foregroundStyle(.secondary)
        }
        .task { await keepCounting() }
    }

    private func keepCounting() async {
        while !Task.isCancelled {
            count = .current
            try? await Task.sleep(for: Self.recountInterval)
        }
    }
}
