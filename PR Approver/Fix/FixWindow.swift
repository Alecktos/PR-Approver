import PRApproverCore
import SwiftUI

/// Claude's fix of one finding: what it changed, as a diff, and the commit to push it in.
struct FixWindow: View {
    static let id = "fix"

    let fix: PRFixes.FixID?
    @Environment(PRList.self) private var prList
    @Environment(PRFixes.self) private var fixes

    var body: some View {
        if let id = fix, let fix = fixes.fixes[id], let pr = prList.pullRequest(id.pr) {
            FixDetail(id: id, fix: fix, pr: pr)
                .navigationTitle(fix.finding.title)
                .navigationSubtitle(pr.repository)
        } else {
            ContentUnavailableView(
                "No Fix to Show",
                systemImage: "wand.and.sparkles",
                description: Text("The fix has been discarded, or the PR is no longer open.")
            )
        }
    }
}

private struct FixDetail: View {
    let id: PRFixes.FixID
    let fix: PRFixes.Fix
    let pr: PullRequest
    @Environment(PRFixes.self) private var fixes

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    FindingSummary(finding: fix.finding, pr: pr)
                    Divider()
                    state
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let made, !made.files.isEmpty {
                Divider()
                CommitBar(id: id, fix: fix, made: made, pr: pr)
                    .id(made.commitMessage)
            }
        }
        .frame(minWidth: 640, minHeight: 420)
    }

    private var made: PRFix? {
        switch fix.state {
        case .ready(let made), .pushing(let made), .pushed(let made, _): made
        case .making, .failed: nil
        }
    }

    @ViewBuilder
    private var state: some View {
        if let made {
            Text(markdown(made.summary)).textSelection(.enabled)
            if made.files.isEmpty {
                Label("Claude changed nothing.", systemImage: "equal.circle")
                Button("Try Again") { fixes.makeAgain(id, of: pr) }
            } else {
                Label("Claude hasn’t built the code or run its tests.", systemImage: "info.circle")
                    .foregroundStyle(.secondary)
                ForEach(made.files) { FixedFile(file: $0) }
            }
            FinishedActivity(activity: fix.activity)
        } else if case .failed(let message) = fix.state {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.attention)
                .textSelection(.enabled)
            Button("Try Again") { fixes.makeAgain(id, of: pr) }
            FinishedActivity(activity: fix.activity)
        } else {
            ActivityView(title: "Claude is making a fix…", activity: fixes.activities[id], maxHeight: 420)
        }
    }
}

private struct FindingSummary: View {
    let finding: PRReview.Finding
    let pr: PullRequest

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(finding.title).font(.headline)
            if let location = finding.location, let url = finding.url(in: pr) {
                Link(location, destination: url).font(.caption.monospaced())
            }
            Text(markdown(finding.details)).foregroundStyle(.secondary)
        }
        .textSelection(.enabled)
    }
}

private struct FixedFile: View {
    let file: ChangedFile

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text(file.path)
                    .font(.callout.monospaced().weight(.medium))
                    .textSelection(.enabled)
                switch file.status {
                case .added: Text("New file").foregroundStyle(.secondary)
                case .removed: Text("Deleted file").foregroundStyle(.secondary)
                case .modified, .renamed, .other: EmptyView()
                }
                ChangeCounts(file: file).font(.callout.monospacedDigit())
            }
            if let lines = file.lines, !lines.isEmpty {
                diff(lines)
            } else {
                Label("This file has no text diff to show.", systemImage: "doc")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func diff(_ lines: [DiffLine]) -> some View {
        let texts = texts(of: lines)
        return ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(lines.indices, id: \.self) { index in
                    DiffLineRow(line: lines[index], text: texts[index], isSelected: false)
                }
            }
            .padding(.vertical, 6)
            .font(.system(.callout, design: .monospaced))
        }
        .background(.background.secondary, in: .rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10).strokeBorder(.separator)
        }
    }

    private func texts(of lines: [DiffLine]) -> [AttributedString] {
        guard let language = SyntaxLanguage(path: file.path) else { return lines.map { AttributedString($0.text) } }
        return SyntaxHighlighter(language: language).highlight(lines.map { ($0.kind.side, $0.text) })
    }
}

/// The commit message, which the user can change, and the buttons that push or discard the fix.
private struct CommitBar: View {
    let id: PRFixes.FixID
    let fix: PRFixes.Fix
    let pr: PullRequest
    @State private var message: String
    @Environment(PRFixes.self) private var fixes
    @Environment(PRList.self) private var prList
    @Environment(\.dismiss) private var dismiss

    init(id: PRFixes.FixID, fix: PRFixes.Fix, made: PRFix, pr: PullRequest) {
        self.id = id
        self.fix = fix
        self.pr = pr
        _message = State(initialValue: made.commitMessage)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if case .pushed(_, let commit) = fix.state {
                Link(destination: commit) {
                    Label("Pushed to the PR", systemImage: "checkmark.circle.fill")
                }
            } else {
                TextField("Commit message", text: $message, axis: .vertical)
                    .lineLimit(1...8)
                    .disabled(isPushing)
                if let error = fix.pushError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.attention)
                        .textSelection(.enabled)
                }
                HStack {
                    Label("\(pr.headRepository ?? pr.repository) · \(pr.headBranch)", systemImage: "arrow.triangle.branch")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help("The branch the fix is pushed to")
                    Spacer()
                    if isPushing { ProgressView().controlSize(.small) }
                    Button("Discard") {
                        fixes.discard(id)
                        dismiss()
                    }
                    Button("Make Again") { fixes.makeAgain(id, of: pr) }
                    Button("Commit and Push", action: push)
                        .buttonStyle(.borderedProminent)
                        .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .disabled(isPushing)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var isPushing: Bool {
        if case .pushing = fix.state { true } else { false }
    }

    private func push() {
        Task {
            guard await fixes.push(id, message: message), !prList.isLoading else { return }
            await prList.refresh()
        }
    }
}
