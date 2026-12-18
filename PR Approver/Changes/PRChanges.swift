import Foundation
import Observation
import PRApproverCore

/// A pull request's changed files, what the developer has picked among them,
/// and so what their next question to Claude is about.
@Observable
final class PRChanges {
    private(set) var files: [ChangedFile]?
    private(set) var loadError: String?
    private(set) var selectedPath: String?
    private(set) var lineSelection: LineSelection?
    var scope = QuestionScope.pullRequest
    /// What the developer looks for in the changed files with Find.
    var searchText = "" {
        didSet { findMatches() }
    }
    private(set) var searchMatches: [DiffMatch] = []
    /// The match Find shows, which Find Next and Find Previous move on from.
    private(set) var currentMatch: DiffMatch?

    /// Fetches the PR's changed files, keeping the picked file when it's still
    /// changed and picking the first otherwise, without changing what the next
    /// question is about.
    func load(_ pr: PullRequest) async {
        loadError = nil
        do {
            let loaded =
                if let demo = Demo.changedFiles(of: pr) {
                    demo
                } else {
                    try await GitHubClient(token: try await GitHubToken.load()).changedFiles(of: pr)
                }
            files = loaded
            if selectedPath == nil || !loaded.contains(where: { $0.path == selectedPath }) {
                selectedPath = loaded.first?.path
            }
            findMatches()
            if let demoLines = Demo.pickedLines, pr.id == Demo.featuredPR {
                show(.lines(demoLines))
            }
        } catch {
            loadError = error.localizedDescription
        }
    }

    var selectedFile: ChangedFile? {
        files?.first { $0.path == selectedPath }
    }

    var searchQuery: SearchQuery { SearchQuery(searchText) }

    /// The changed files, or while the developer looks for something, those that hold it.
    var shownFiles: [ChangedFile]? {
        searchQuery.isEmpty ? files : files?.matching(searchQuery)
    }

    /// The developer picks a file, which their next question is then about.
    func select(_ path: String?) {
        selectedPath = path
        if currentMatch?.path != path { currentMatch = searchMatches.first { $0.path == path } }
        if lineSelection?.path != path { lineSelection = nil }
        scope = path == nil ? .pullRequest : .file
    }

    /// The developer picks lines, which their next question is then about.
    func select(_ lines: LineSelection?) {
        lineSelection = lines
        scope = lines == nil ? .file : .lines
    }

    func findNext() {
        moveMatch(by: 1)
    }

    func findPrevious() {
        moveMatch(by: -1)
    }

    /// Finds what the developer looks for, showing its first match in the picked file, or else the first anywhere.
    private func findMatches() {
        searchMatches = files?.matches(of: searchQuery) ?? []
        show(searchMatches.first { $0.path == selectedPath } ?? searchMatches.first)
    }

    private func moveMatch(by step: Int) {
        guard !searchMatches.isEmpty else { return }
        let index = currentMatch.flatMap(searchMatches.firstIndex) ?? (step > 0 ? -1 : 0)
        show(searchMatches[(index + step + searchMatches.count) % searchMatches.count])
    }

    private func show(_ match: DiffMatch?) {
        currentMatch = match
        if let match, match.path != selectedPath { select(match.path) }
    }

    /// Picks again what an earlier question was about.
    func show(_ subject: PRChat.Subject) {
        switch subject {
        case .file(let path):
            select(path)
        case .lines(let lines):
            select(lines.path)
            select(LineSelection(path: lines.path, anchor: lines.range.lowerBound, end: lines.range.upperBound))
        case .pullRequest, .codebase:
            break
        }
    }

    var scopeChoices: [QuestionScope] {
        var choices: [QuestionScope] = []
        if lineSelection != nil { choices.append(.lines) }
        if selectedFile != nil { choices.append(.file) }
        return choices + [.pullRequest, .codebase]
    }

    var subject: PRChat.Subject {
        switch scope {
        case .lines:
            if let lines = pickedLines { return .lines(lines) }
            return selectedPath.map { .file(path: $0) } ?? .pullRequest
        case .file:
            return selectedPath.map { .file(path: $0) } ?? .pullRequest
        case .pullRequest:
            return .pullRequest
        case .codebase:
            return .codebase
        }
    }

    private var pickedLines: PRChat.Lines? {
        guard let lineSelection, let lines = files?.first(where: { $0.path == lineSelection.path })?.lines,
            lines.indices.contains(lineSelection.range.upperBound),
            let numbers = lines.numbers(in: lineSelection.range)
        else { return nil }
        return PRChat.Lines(
            path: lineSelection.path,
            range: lineSelection.range,
            numbers: numbers,
            excerpt: lines[lineSelection.range].filter { $0.kind != .hunk }.map(\.diffText).joined(separator: "\n")
        )
    }
}

/// Lines picked in a file's diff: the first one clicked, and the one a drag or Shift-click extended to.
struct LineSelection: Hashable {
    let path: String
    let anchor: Int
    var end: Int

    var range: ClosedRange<Int> { min(anchor, end)...max(anchor, end) }
}

/// What the next question is about, among what's picked in the window.
enum QuestionScope: Hashable {
    case lines, file, pullRequest, codebase
}
