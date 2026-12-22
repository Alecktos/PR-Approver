import PRApproverCore
import SwiftUI

struct OverviewPage: View {
    let walkthrough: PRWalkthrough
    let pr: PullRequest
    let open: (TourPage) -> Void
    @Environment(PRWalkthroughs.self) private var walkthroughs

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Label("Code Walkthrough", systemImage: "map.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                Text(pr.title)
                    .font(.largeTitle.bold())
                Text("\(pr.repository) · by \(pr.author) · made \(walkthrough.date, format: .relative(presentation: .named))")
                    .foregroundStyle(.secondary)
            }
            freshness
            FindableText(markdown(walkthrough.overview))
                .font(.title3)
                .lineSpacing(3)
            FlowMap(flows: walkthrough.flows, open: open)
            FinishedActivity(activity: walkthrough.activity)
        }
        .textSelection(.enabled)
    }

    @ViewBuilder
    private var freshness: some View {
        if walkthroughs.making.contains(pr.id) {
            ActivityView(title: "Claude is making a new walkthrough…", activity: walkthroughs.activities[pr.id])
        } else if let failure = walkthroughs.failures[pr.id] {
            Label(failure.message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.attention)
            FinishedActivity(activity: failure.activity)
        } else if walkthrough.isOutdated(for: pr) {
            HStack {
                Label("The PR has new commits since this walkthrough.", systemImage: "clock.arrow.circlepath")
                    .foregroundStyle(.attention)
                Button("Make Again") { walkthroughs.make(pr) }
            }
        }
    }
}

/// The flows the story follows, each with the steps it takes through the code.
private struct FlowMap: View {
    let flows: [PRWalkthrough.Flow]
    let open: (TourPage) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Flows in the Story")
                .font(.headline)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(flows.indices, id: \.self) { index in
                    FlowRow(flow: flows[index], number: index + 1) { open(.flow(index)) }
                    if index < flows.count - 1 {
                        Divider()
                    }
                }
            }
            .background(.background.secondary, in: .rect(cornerRadius: 10))
        }
    }
}

private struct FlowRow: View {
    let flow: PRWalkthrough.Flow
    let number: Int
    let open: () -> Void

    private var route: String {
        flow.steps.map(\.title).joined(separator: " → ")
    }

    var body: some View {
        Button(action: open) {
            HStack(alignment: .top, spacing: 12) {
                Text("\(number)")
                    .font(.callout.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(.tint))
                VStack(alignment: .leading, spacing: 4) {
                    FindableText(flow.title).font(.headline)
                    FindableText(markdown(flow.story))
                    FindableText(route)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
