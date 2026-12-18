import PRApproverCore
import SwiftUI

struct FileDiff: View {
    let file: ChangedFile
    let pr: PullRequest
    let search: SearchQuery
    /// The line of the match Find shows, when it's in this file.
    let currentMatch: Int?
    @Binding var selection: LineSelection?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let lines = file.lines, !lines.isEmpty {
                DiffLines(lines: lines, path: file.path, search: search, currentMatch: currentMatch, selection: $selection)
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
    let search: SearchQuery
    let currentMatch: Int?
    @Binding var selection: LineSelection?
    @State private var highlighted: [AttributedString]?
    @State private var rowFrames: [Int: CGRect] = [:]
    @State private var drag: Drag?

    /// The lines picked when a drag began, so a click on a lone picked line can unpick it.
    private struct Drag {
        let previous: LineSelection?
        let start: Int
    }

    nonisolated private static let coordinateSpace = "diffLines"

    var body: some View {
        GeometryReader { viewport in
            ScrollViewReader { proxy in
                ScrollView([.vertical, .horizontal]) {
                    VStack(alignment: .leading, spacing: 0) {
                        longestRow
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(lines.indices, id: \.self) { index in
                                DiffLineRow(line: lines[index], text: text(at: index), isSelected: isSelected(index))
                                    .frame(minWidth: viewport.size.width, alignment: .leading)
                                    .contentShape(Rectangle())
                                    .onGeometryChange(for: CGRect.self) {
                                        $0.frame(in: .named(Self.coordinateSpace))
                                    } action: {
                                        rowFrames[index] = $0
                                    }
                                    .id(index)
                            }
                        }
                        .coordinateSpace(.named(Self.coordinateSpace))
                        .gesture(picking)
                    }
                    .padding(.vertical, 6)
                    .font(.system(.callout, design: .monospaced))
                }
                .onAppear {
                    if let line = currentMatch ?? pickedLine { proxy.scrollTo(line, anchor: .leading) }
                }
                .onChange(of: currentMatch) {
                    if let currentMatch { proxy.scrollTo(currentMatch, anchor: .leading) }
                }
            }
        }
        .task { highlighted = await Self.highlight(lines, path: path) }
    }

    /// A LazyVStack is only as wide as the rows it has laid out, which leaves a
    /// horizontal ScrollView nothing to scroll to, so this invisible copy of the
    /// longest line sets the width.
    @ViewBuilder private var longestRow: some View {
        if let longest = lines.max(by: { $0.text.count < $1.text.count }) {
            DiffLineRow(line: longest, text: AttributedString(longest.text), isSelected: false)
                .frame(height: 0)
                .hidden()
        }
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
                    drag.previous == LineSelection(path: path, anchor: drag.start, end: drag.start)
                else { return }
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

    private var pickedLine: Int? {
        guard let selection, selection.path == path else { return nil }
        return selection.range.lowerBound
    }

    private func text(at index: Int) -> AttributedString {
        (highlighted?[index] ?? AttributedString(lines[index].text)).highlighting(search, isCurrent: index == currentMatch)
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
                Label(
                    "Lines \(numbers) picked. Ask Claude about them in the chat.", systemImage: "text.line.first.and.arrowtriangle.forward")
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
