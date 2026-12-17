import SwiftUI

/// The pull request's changed files, with a conversation with Claude about
/// picked lines, a file, the whole PR or the codebase.
struct ChangesWindow: View {
    static let id = "changes"

    let pr: PullRequest.ID?
    let model: ApprovalModel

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

/// Lines picked in a file's diff: the first one clicked, and the one a Shift-click extended to.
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

private struct PRExplorer: View {
    let pr: PullRequest
    let chats: PRChats
    let review: PRReview?
    @State private var files: [ChangedFile]?
    @State private var loadError: String?
    @State private var selectedPath: String?
    @State private var lineSelection: LineSelection?
    @State private var scope = QuestionScope.pullRequest
    @State private var isChatShown = true

    private var selectedFile: ChangedFile? {
        files?.first { $0.path == selectedPath }
    }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 220, ideal: 280, max: 420)
        } detail: {
            detail
        }
        .inspector(isPresented: $isChatShown) {
            ChatPanel(pr: pr, chats: chats, review: review, subject: subject, scope: $scope, choices: scopeChoices, show: show)
                .inspectorColumnWidth(min: 320, ideal: 420, max: 640)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Chat", systemImage: "sidebar.right") { isChatShown.toggle() }
                    .help("Show or hide the conversation with Claude")
            }
        }
        .frame(minWidth: 900, minHeight: 520)
        .task(id: pr.headCommit) { await loadFiles() }
    }

    private var pickedPath: Binding<String?> {
        Binding {
            selectedPath
        } set: { path in
            selectedPath = path
            if lineSelection?.path != path { lineSelection = nil }
            scope = path == nil ? .pullRequest : .file
        }
    }

    private var pickedLineSelection: Binding<LineSelection?> {
        Binding {
            lineSelection
        } set: { selection in
            lineSelection = selection
            scope = selection == nil ? .file : .lines
        }
    }

    @ViewBuilder
    private var sidebar: some View {
        if let files {
            FileTree(files: files, selection: pickedPath)
        } else if let loadError {
            ContentUnavailableView {
                Label("Couldn’t Load the Changes", systemImage: "exclamationmark.triangle")
            } description: {
                Text(loadError)
            } actions: {
                Button("Try Again") { Task { await loadFiles() } }
            }
        } else {
            ProgressView()
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let file = selectedFile {
            FileDiff(file: file, pr: pr, selection: pickedLineSelection) { scope = .file }
                .id(file.path)
        } else {
            ContentUnavailableView(
                "Select a File",
                systemImage: "doc.text.magnifyingglass",
                description: Text("Pick a changed file to see its diff.")
            )
        }
    }

    private var scopeChoices: [QuestionScope] {
        var choices: [QuestionScope] = []
        if lineSelection != nil { choices.append(.lines) }
        if selectedFile != nil { choices.append(.file) }
        return choices + [.pullRequest, .codebase]
    }

    private var subject: PRChat.Subject {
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
              lines.indices.contains(lineSelection.range.upperBound) else { return nil }
        guard let numbers = lines.numbers(in: lineSelection.range) else { return nil }
        return PRChat.Lines(
            path: lineSelection.path,
            range: lineSelection.range,
            numbers: numbers,
            excerpt: lines[lineSelection.range].filter { $0.kind != .hunk }.map(\.diffText).joined(separator: "\n")
        )
    }

    /// Shows what an earlier question was about.
    private func show(_ subject: PRChat.Subject) {
        switch subject {
        case .file(let path):
            pickedPath.wrappedValue = path
        case .lines(let lines):
            pickedPath.wrappedValue = lines.path
            pickedLineSelection.wrappedValue = LineSelection(path: lines.path, anchor: lines.range.lowerBound, end: lines.range.upperBound)
        case .pullRequest, .codebase:
            break
        }
    }

    private func loadFiles() async {
        loadError = nil
        do {
            let client = GitHubClient(token: try await GitHubToken.load())
            let loaded = try await client.changedFiles(of: pr)
            files = loaded
            if selectedPath == nil || !loaded.contains(where: { $0.path == selectedPath }) {
                selectedPath = loaded.first?.path
            }
        } catch {
            loadError = error.localizedDescription
        }
    }
}

private extension [DiffLine] {
    /// The line numbers of the lines in the range, as the developer sees them, such as `42–45`.
    func numbers(in range: ClosedRange<Int>) -> String? {
        let numbers = self[range].compactMap { $0.kind == .hunk ? nil : $0.number }
        guard let first = numbers.first, let last = numbers.last else { return nil }
        return first == last ? "\(first)" : "\(first)–\(last)"
    }
}

private extension DiffLine.Kind {
    var side: DiffSide {
        switch self {
        case .hunk: .hunk
        case .added: .added
        case .removed: .removed
        case .context: .both
        }
    }
}

private extension DiffLine {
    var diffText: String {
        switch kind {
        case .added: "+\(text)"
        case .removed: "-\(text)"
        case .context, .hunk: " \(text)"
        }
    }
}

private struct FileTree: View {
    let files: [ChangedFile]
    @Binding var selection: String?

    var body: some View {
        List(selection: $selection) {
            Section {
                TreeRows(nodes: FileTreeNode.tree(of: files))
            } header: {
                Text("\(files.count) changed files")
            }
        }
    }
}

private struct TreeRows: View {
    let nodes: [FileTreeNode]

    var body: some View {
        ForEach(nodes) { node in
            if let children = node.children {
                FolderRow(node: node, children: children)
            } else if let file = node.file {
                FileRow(name: node.name, file: file)
                    .tag(file.path)
            }
        }
    }
}

private struct FolderRow: View {
    let node: FileTreeNode
    let children: [FileTreeNode]
    @State private var isExpanded = true

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            TreeRows(nodes: children)
        } label: {
            Label(node.name, systemImage: "folder")
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}

private struct FileRow: View {
    let name: String
    let file: ChangedFile

    var body: some View {
        HStack(spacing: 6) {
            Label {
                Text(name).lineLimit(1).truncationMode(.middle)
            } icon: {
                Image(systemName: file.status.symbol)
            }
            .help(file.status.description)
            Spacer(minLength: 4)
            ChangeCounts(file: file)
                .font(.caption.monospacedDigit())
        }
    }
}

/// Added lines in blue marked +, and removed lines in orange marked −.
private struct ChangeCounts: View {
    let file: ChangedFile

    var body: some View {
        HStack(spacing: 4) {
            if file.additions > 0 {
                Text(verbatim: "+\(file.additions)").foregroundStyle(.positive)
            }
            if file.deletions > 0 {
                Text(verbatim: "−\(file.deletions)").foregroundStyle(.attention)
            }
        }
    }
}

private extension ChangedFile.Status {
    var symbol: String {
        switch self {
        case .added: "plus.square"
        case .removed: "minus.square"
        case .modified: "square.and.pencil"
        case .renamed: "arrow.right.square"
        case .other: "doc"
        }
    }

    var description: String {
        switch self {
        case .added: String(localized: "Added")
        case .removed: String(localized: "Deleted")
        case .modified: String(localized: "Modified")
        case .renamed: String(localized: "Renamed")
        case .other: String(localized: "Changed")
        }
    }
}

private struct FileDiff: View {
    let file: ChangedFile
    let pr: PullRequest
    @Binding var selection: LineSelection?
    let askAboutFile: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let lines = file.lines, !lines.isEmpty {
                DiffLines(lines: lines, path: file.path, selection: $selection)
                Divider()
                SelectionBar(lines: lines, path: file.path, selection: $selection)
            } else {
                ContentUnavailableView(
                    "No Diff to Show",
                    systemImage: "doc",
                    description: Text("GitHub doesn’t show a diff of this file, for example because it’s binary or very large.")
                )
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(file.path)
                    .font(.callout.monospaced().weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.head)
                    .textSelection(.enabled)
                if let previousPath = file.previousPath {
                    Text("Renamed from \(previousPath)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            ChangeCounts(file: file)
                .font(.callout.monospacedDigit())
            Spacer()
            Button("Ask About File", systemImage: "questionmark.bubble", action: askAboutFile)
            if let url = pr.changesURL(path: file.path, line: nil) {
                Link(destination: url) {
                    Label("Open on GitHub", systemImage: "arrow.up.right.square")
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// The diff's lines. Click a line to pick it, drag across lines or Shift-click
/// to pick a range, and click a lone picked line again to unpick it.
private struct DiffLines: View {
    let lines: [DiffLine]
    let path: String
    @Binding var selection: LineSelection?
    @State private var highlighted: [AttributedString]?
    @State private var rowFrames: [Int: CGRect] = [:]
    @State private var drag: Drag?

    /// The lines picked when a drag began, so a click on a lone picked line can unpick it.
    private struct Drag {
        let previous: LineSelection?
        let start: Int
    }

    private static let coordinateSpace = "diffLines"

    var body: some View {
        GeometryReader { viewport in
            ScrollViewReader { proxy in
                ScrollView([.vertical, .horizontal]) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(lines.indices, id: \.self) { index in
                            DiffLineRow(line: lines[index], text: text(at: index), isSelected: isSelected(index))
                                .frame(minWidth: viewport.size.width, alignment: .leading)
                                .contentShape(Rectangle())
                                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.coordinateSpace)) } action: {
                                    rowFrames[index] = $0
                                }
                                .id(index)
                        }
                    }
                    .coordinateSpace(.named(Self.coordinateSpace))
                    .gesture(picking)
                    .padding(.vertical, 6)
                    .font(.system(.callout, design: .monospaced))
                }
                .onAppear {
                    if let selection, selection.path == path { proxy.scrollTo(selection.range.lowerBound, anchor: .center) }
                }
            }
        }
        .task { highlighted = await Self.highlight(lines, path: path) }
    }

    private var picking: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.coordinateSpace))
            .onChanged { value in
                guard let index = row(at: value.location.y) else { return }
                if let drag {
                    guard selection?.end != index else { return }
                    selection = LineSelection(path: path, anchor: selection?.anchor ?? drag.start, end: index)
                } else {
                    begin(at: index)
                }
            }
            .onEnded { value in
                defer { drag = nil }
                guard let drag, row(at: value.location.y) == drag.start,
                      drag.previous == LineSelection(path: path, anchor: drag.start, end: drag.start) else { return }
                selection = nil
            }
    }

    private func begin(at index: Int) {
        guard lines[index].kind != .hunk else { return }
        drag = Drag(previous: selection, start: index)
        if NSEvent.modifierFlags.contains(.shift), let selection, selection.path == path {
            self.selection = LineSelection(path: path, anchor: selection.anchor, end: index)
        } else {
            selection = LineSelection(path: path, anchor: index, end: index)
        }
    }

    private func row(at y: CGFloat) -> Int? {
        rowFrames.first { $0.value.minY <= y && y < $0.value.maxY }?.key
    }

    private func text(at index: Int) -> AttributedString {
        highlighted?[index] ?? AttributedString(lines[index].text)
    }

    @concurrent
    private static func highlight(_ lines: [DiffLine], path: String) async -> [AttributedString]? {
        guard let language = SyntaxLanguage(path: path) else { return nil }
        return SyntaxHighlighter(language: language).highlight(lines.map { ($0.kind.side, $0.text) })
    }

    private func isSelected(_ index: Int) -> Bool {
        guard let selection, selection.path == path else { return false }
        return selection.range.contains(index)
    }
}

/// Says which lines are picked, or how to pick them.
private struct SelectionBar: View {
    let lines: [DiffLine]
    let path: String
    @Binding var selection: LineSelection?

    var body: some View {
        HStack {
            if let selection, selection.path == path, let numbers = lines.numbers(in: selection.range) {
                Label("Lines \(numbers) picked. Ask Claude about them in the chat.", systemImage: "text.line.first.and.arrowtriangle.forward")
                Spacer()
                Button("Clear") { self.selection = nil }
            } else {
                Label("Click a line, or drag or Shift-click to pick several, to ask Claude about them.", systemImage: "hand.point.up.left")
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

private struct DiffLineRow: View {
    let line: DiffLine
    let text: AttributedString
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if line.kind == .hunk {
                Text(line.text)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 12)
                    .padding(.vertical, 3)
            } else {
                number(line.oldNumber)
                number(line.newNumber)
                Text(marker)
                    .fontWeight(.bold)
                    .foregroundStyle(tint ?? .secondary)
                    .frame(width: 18, alignment: .leading)
                Text(line.text.isEmpty ? AttributedString(" ") : text)
                    .fixedSize()
                    .padding(.trailing, 16)
            }
        }
        .padding(.vertical, 1)
        .background(background)
        .overlay(alignment: .leading) {
            if isSelected {
                Rectangle().fill(.tint).frame(width: 3)
            } else if let tint {
                Rectangle().fill(tint).frame(width: 3)
            }
        }
    }

    private func number(_ number: Int?) -> some View {
        Text(number.map(String.init) ?? "")
            .foregroundStyle(.tertiary)
            .frame(width: 44, alignment: .trailing)
            .padding(.trailing, 8)
    }

    private var marker: String {
        switch line.kind {
        case .added: "+"
        case .removed: "−"
        case .context, .hunk: " "
        }
    }

    private var tint: Color? {
        switch line.kind {
        case .added: .positive
        case .removed: .attention
        case .context, .hunk: nil
        }
    }

    private var background: AnyShapeStyle {
        if isSelected { return AnyShapeStyle(.tint.opacity(0.25)) }
        if line.kind == .hunk { return AnyShapeStyle(.background.secondary) }
        return AnyShapeStyle((tint ?? .clear).opacity(0.12))
    }
}
