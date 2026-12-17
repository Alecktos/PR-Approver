import PRApproverCore
import SwiftUI

struct OverviewPage: View {
    let walkthrough: PRWalkthrough
    let pr: PullRequest
    let start: () -> Void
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
            Text(markdown(walkthrough.overview))
                .font(.title3)
                .lineSpacing(3)
            FileMap(stops: walkthrough.stops)
            if !walkthrough.stops.isEmpty {
                Button(action: start) {
                    Label("Start the Walkthrough", systemImage: "arrow.right")
                        .labelStyle(TrailingIconLabelStyle())
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.extraLarge)
            }
        }
        .textSelection(.enabled)
    }

    @ViewBuilder
    private var freshness: some View {
        if walkthroughs.making.contains(pr.id) {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Claude is making a new walkthrough…")
            }
        } else if let failure = walkthroughs.failures[pr.id] {
            Label(failure, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.attention)
        } else if walkthrough.isOutdated(for: pr) {
            HStack {
                Label("The PR has new commits since this walkthrough.", systemImage: "clock.arrow.circlepath")
                    .foregroundStyle(.attention)
                Button("Make Again") { walkthroughs.make(pr) }
            }
        }
    }
}

/// The files on the route, each with the numbers of the stops in it.
private struct FileMap: View {
    let stops: [PRWalkthrough.Stop]

    private var files: [(path: String, stops: [(number: Int, stop: PRWalkthrough.Stop)])] {
        var order: [String] = []
        var stopsByFile: [String: [(Int, PRWalkthrough.Stop)]] = [:]
        for (index, stop) in stops.enumerated() {
            if stopsByFile[stop.path] == nil { order.append(stop.path) }
            stopsByFile[stop.path, default: []].append((index + 1, stop))
        }
        return order.map { ($0, stopsByFile[$0] ?? []) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Files on the Route")
                .font(.headline)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(files, id: \.path) { file in
                    HStack(spacing: 10) {
                        Image(systemName: "doc.text")
                            .foregroundStyle(.secondary)
                        Text(file.path)
                            .font(.callout.monospaced())
                            .lineLimit(1)
                            .truncationMode(.head)
                        Spacer(minLength: 12)
                        ForEach(file.stops, id: \.number) { entry in
                            Text("\(entry.number)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(.white)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(entry.stop.role.tint))
                                .help(entry.stop.title)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    if file.path != files.last?.path {
                        Divider()
                    }
                }
            }
            .background(.background.secondary, in: .rect(cornerRadius: 10))
        }
    }
}
