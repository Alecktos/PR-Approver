import PRApproverCore
import SwiftUI

struct WalkthroughTour: View {
    let walkthrough: PRWalkthrough
    let pr: PullRequest
    let walkthroughs: PRWalkthroughs
    @State private var position = 0
    @State private var isMovingForward = true

    private var lastPosition: Int { walkthrough.stops.count }

    private var currentStop: PRWalkthrough.Stop? {
        position == 0 ? nil : walkthrough.stops[position - 1]
    }

    var body: some View {
        HStack(spacing: 0) {
            RouteSidebar(walkthrough: walkthrough, position: position, select: go)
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
    }

    @ViewBuilder
    private var page: some View {
        if let stop = currentStop {
            StopPage(stop: stop, number: position, count: walkthrough.stops.count, pr: pr)
        } else {
            OverviewPage(walkthrough: walkthrough, pr: pr, walkthroughs: walkthroughs) { go(to: 1) }
        }
    }

    private var controls: some View {
        HStack {
            Button("Previous", systemImage: "chevron.left") { go(to: position - 1) }
                .keyboardShortcut(.leftArrow, modifiers: [])
                .disabled(position == 0)
            Spacer()
            RouteProgress(count: lastPosition + 1, position: position)
            Spacer()
            if position == lastPosition {
                Button("Back to Start", systemImage: "arrow.uturn.backward") { go(to: 0) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
            } else {
                Button { go(to: position + 1) } label: {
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
    let count: Int
    let position: Int

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index <= position ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                    .frame(width: index == position ? 22 : 8, height: 8)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(position == 0 ? "Overview" : "Stop \(position) of \(count - 1)")
    }
}
