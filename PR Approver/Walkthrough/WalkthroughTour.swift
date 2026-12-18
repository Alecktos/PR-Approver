import PRApproverCore
import SwiftUI

struct WalkthroughTour: View {
    let walkthrough: PRWalkthrough
    let pr: PullRequest
    @State private var position = 0
    @State private var isMovingForward = true
    @State private var searchText = ""
    @FocusState private var isSearchFocused: Bool

    private var pages: [TourPage] { walkthrough.tourPages }
    private var lastPosition: Int { pages.count - 1 }
    private var searchQuery: SearchQuery { SearchQuery(searchText) }

    /// The positions of the pages that show what the developer looks for with Find.
    private var matchingPositions: [Int] {
        guard !searchQuery.isEmpty else { return [] }
        return pages.indices.filter { walkthrough.texts(on: pages[$0]).contains(where: searchQuery.matches) }
    }

    var body: some View {
        HStack(spacing: 0) {
            RouteSidebar(
                walkthrough: walkthrough, pages: pages, position: position,
                matchingPositions: searchQuery.isEmpty ? nil : Set(matchingPositions), select: go
            )
            .frame(width: 270)
            Divider()
            VStack(spacing: 0) {
                ScrollView {
                    page
                        .padding(28)
                        .frame(maxWidth: 860, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        .id(position)
                        .transition(.push(from: isMovingForward ? .trailing : .leading))
                }
                .clipped()
                Divider()
                controls
            }
        }
        .environment(\.findQuery, searchQuery)
        .searchable(text: $searchText, placement: .toolbar, prompt: "Search the Walkthrough")
        .searchFocused($isSearchFocused)
        .onSubmit(of: .search) { findNext() }
        .onChange(of: searchText) { showFirstMatchUnlessShown() }
        .focusedSceneValue(\.find, findActions)
        .task { await playByItself() }
    }

    private var findActions: FindActions {
        var actions = FindActions { isSearchFocused = true }
        if !matchingPositions.isEmpty {
            actions.next = findNext
            actions.previous = findPrevious
        }
        return actions
    }

    private func showFirstMatchUnlessShown() {
        let matches = matchingPositions
        if !matches.contains(position), let first = matches.first { go(to: first) }
    }

    private func findNext() {
        let matches = matchingPositions
        if let next = matches.first(where: { $0 > position }) ?? matches.first { go(to: next) }
    }

    private func findPrevious() {
        let matches = matchingPositions
        if let previous = matches.last(where: { $0 < position }) ?? matches.last { go(to: previous) }
    }

    /// Moves on a page at a time, back to the start after the last, in the demo made for screen recordings.
    private func playByItself() async {
        guard let interval = Demo.tourInterval else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: interval)
            go(to: position == lastPosition ? 0 : position + 1)
        }
    }

    @ViewBuilder
    private var page: some View {
        switch pages[position] {
        case .overview:
            OverviewPage(walkthrough: walkthrough, pr: pr, open: go)
        case .flow(let flow):
            FlowPage(flow: walkthrough.flows[flow], number: flow + 1, count: walkthrough.flows.count) { step in
                go(to: .step(flow: flow, step: step))
            }
        case .step(let flow, let step):
            StepPage(flow: walkthrough.flows[flow], step: step, pr: pr)
        }
    }

    private var controls: some View {
        HStack {
            Button("Previous", systemImage: "chevron.left") { go(to: position - 1) }
                .keyboardShortcut(.leftArrow, modifiers: [])
                .disabled(position == 0)
            Spacer()
            RouteProgress(pages: pages, position: position)
            Spacer()
            if position == lastPosition {
                Button("Back to Start", systemImage: "arrow.uturn.backward") { go(to: 0) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
            } else {
                Button {
                    go(to: position + 1)
                } label: {
                    Label(position == 0 ? "Start" : "Next", systemImage: "chevron.right")
                        .labelStyle(TrailingIconLabelStyle())
                }
                .keyboardShortcut(.rightArrow, modifiers: [])
                .buttonStyle(.borderedProminent)
            }
        }
        .controlSize(.large)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func go(to page: TourPage) {
        if let index = pages.firstIndex(of: page) { go(to: index) }
    }

    private func go(to newPosition: Int) {
        guard (0...lastPosition).contains(newPosition), newPosition != position else { return }
        isMovingForward = newPosition > position
        withAnimation(.smooth(duration: 0.35)) {
            position = newPosition
        }
    }
}

struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.title
            configuration.icon
        }
    }
}

private struct RouteProgress: View {
    let pages: [TourPage]
    let position: Int

    var body: some View {
        HStack(spacing: 5) {
            ForEach(pages.indices, id: \.self) { index in
                Capsule()
                    .fill(index <= position ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                    .frame(width: index == position ? 22 : 8, height: 8)
                    .padding(.leading, index > 0 && pages[index].startsAFlow ? 6 : 0)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        switch pages[position] {
        case .overview: String(localized: "Overview")
        case .flow(let flow): String(localized: "Flow \(flow + 1)")
        case .step(let flow, let step): String(localized: "Flow \(flow + 1), step \(step + 1)")
        }
    }
}

extension TourPage {
    fileprivate var startsAFlow: Bool {
        if case .flow = self { true } else { false }
    }
}
