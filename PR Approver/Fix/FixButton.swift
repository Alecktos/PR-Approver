import PRApproverCore
import SwiftUI

/// Has Claude fix a finding, or opens the fix it's making or has made.
struct FixButton: View {
    let finding: PRReview.Finding
    let index: Int
    let review: PRReview
    let pr: PullRequest
    @Environment(PRFixes.self) private var fixes
    @Environment(\.openWindow) private var openWindow

    private var id: PRFixes.FixID {
        PRFixes.FixID(pr: pr.id, reviewDate: review.date, finding: index)
    }

    var body: some View {
        if let commit = finding.fixCommit {
            Link(destination: commit) {
                Label("Fix Pushed to the PR", systemImage: "checkmark.circle.fill")
            }
        } else {
            Button(title, systemImage: "wand.and.sparkles") {
                fixes.start(id, for: finding, in: review, of: pr)
                openWindow(id: FixWindow.id, value: id)
            }
            .help("Claude changes the code, and you see the diff before anything is pushed")
        }
    }

    private var title: LocalizedStringKey {
        switch fixes.fixes[id]?.state {
        case nil: "Fix with Claude"
        case .making: "Making a Fix…"
        case .failed, .ready, .pushing, .pushed: "Show Fix"
        }
    }
}
