import SwiftUI

/// Claude's guided route through a pull request's changes, one stop at a time.
struct WalkthroughWindow: View {
    static let id = "walkthrough"

    let pr: PullRequest.ID?
    let model: ApprovalModel

    var body: some View {
        if let pr = pr.flatMap(model.pullRequest) {
            WalkthroughLoader(pr: pr, walkthroughs: model.walkthroughs)
                .navigationTitle(pr.title)
                .navigationSubtitle(pr.repository)
        } else if model.isLoading {
            ProgressView("Loading PRs…")
        } else {
            ContentUnavailableView(
                "PR Not Found",
                systemImage: "map",
                description: Text("The PR is no longer open.")
            )
        }
    }
}

private struct WalkthroughLoader: View {
    let pr: PullRequest
    let walkthroughs: PRWalkthroughs
    @AppStorage(ContentLanguage.storageKey) private var language = ContentLanguage.app

    private var translation: TranslationID { TranslationID(pr: pr.id, language: language) }

    var body: some View {
        Group {
            if let walkthrough = walkthroughs.walkthroughs[pr.id] {
                WalkthroughTour(walkthrough: walkthrough.in(language) ?? walkthrough, pr: pr, walkthroughs: walkthroughs)
                    .id(walkthrough.date)
                    .safeAreaInset(edge: .top, spacing: 0) { translationBar }
            } else if walkthroughs.making.contains(pr.id) {
                PlanningRoute()
            } else if let failure = walkthroughs.failures[pr.id] {
                ContentUnavailableView {
                    Label("Couldn’t Make a Walkthrough", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(failure)
                } actions: {
                    Button("Try Again") { walkthroughs.make(pr) }
                }
            } else {
                Color.clear
            }
        }
        .frame(minWidth: 820, minHeight: 520)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                ContentLanguagePicker()
            }
        }
        .onAppear {
            if walkthroughs.walkthroughs[pr.id] == nil, walkthroughs.failures[pr.id] == nil {
                walkthroughs.make(pr)
            }
        }
        .task(id: [AnyHashable(translation), AnyHashable(walkthroughs.walkthroughs[pr.id]?.date)]) {
            await walkthroughs.translate(pr.id, to: language)
        }
    }

    @ViewBuilder
    private var translationBar: some View {
        if walkthroughs.translating.contains(translation) || walkthroughs.translationErrors[translation] != nil {
            VStack(spacing: 0) {
                TranslationStatus(
                    language: language,
                    isTranslating: walkthroughs.translating.contains(translation),
                    error: walkthroughs.translationErrors[translation]
                ) {
                    Task { await walkthroughs.translate(pr.id, to: language) }
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                Divider()
            }
            .background(.bar)
        }
    }
}

private struct PlanningRoute: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
                .symbolEffect(.pulse)
            Text("Claude is planning a route through the PR…")
                .font(.title3.weight(.semibold))
            Text("It reads the changes and picks the parts worth understanding. This usually takes a minute or two.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
        }
        .padding()
    }
}

private struct WalkthroughTour: View {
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

private struct TrailingIconLabelStyle: LabelStyle {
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

private struct RouteSidebar: View {
    let walkthrough: PRWalkthrough
    let position: Int
    let select: (Int) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Route")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 14)
                RouteRow(position: 0, current: position, isLast: walkthrough.stops.isEmpty, select: select) {
                    Text("Overview").font(.headline)
                    Text("\(walkthrough.stops.count) stops").foregroundStyle(.secondary)
                } marker: {
                    Image(systemName: "flag.fill").font(.caption.bold())
                }
                ForEach(walkthrough.stops.indices, id: \.self) { index in
                    let stop = walkthrough.stops[index]
                    RouteRow(position: index + 1, current: position, isLast: index == walkthrough.stops.count - 1, select: select) {
                        Text(stop.title).font(.headline)
                        RoleLabel(role: stop.role).font(.caption)
                        Text(stop.path.fileName)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } marker: {
                        Text("\(index + 1)").font(.callout.weight(.bold).monospacedDigit())
                    }
                }
            }
            .padding(20)
        }
        .background(.background.secondary)
    }
}

private struct RouteRow<Content: View, Marker: View>: View {
    let position: Int
    let current: Int
    let isLast: Bool
    let select: (Int) -> Void
    @ViewBuilder let content: Content
    @ViewBuilder let marker: Marker

    private static var markerSize: CGFloat { 30 }

    private var isCurrent: Bool { position == current }
    private var isVisited: Bool { position <= current }

    var body: some View {
        Button { select(position) } label: {
            HStack(alignment: .top, spacing: 12) {
                marker
                    .foregroundStyle(isVisited ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                    .frame(width: Self.markerSize, height: Self.markerSize)
                    .background {
                        Circle().fill(isVisited ? AnyShapeStyle(.tint) : AnyShapeStyle(.background))
                    }
                    .overlay {
                        Circle().strokeBorder(isVisited ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary), lineWidth: 2)
                    }
                    .padding(isCurrent ? 3 : 0)
                    .overlay {
                        if isCurrent {
                            Circle().strokeBorder(.tint.opacity(0.35), lineWidth: 3)
                        }
                    }
                    .padding(isCurrent ? 0 : 3)
                VStack(alignment: .leading, spacing: 3) {
                    content
                }
                .padding(.top, 5)
                .padding(.bottom, 22)
                .opacity(isCurrent ? 1 : 0.75)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(alignment: .topLeading) {
            if !isLast {
                Rectangle()
                    .fill(position < current ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                    .frame(width: 3)
                    .padding(.top, Self.markerSize + 6)
                    .offset(x: (Self.markerSize + 6) / 2 - 1.5)
            }
        }
    }
}

private struct OverviewPage: View {
    let walkthrough: PRWalkthrough
    let pr: PullRequest
    let walkthroughs: PRWalkthroughs
    let start: () -> Void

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

private struct StopPage: View {
    let stop: PRWalkthrough.Stop
    let number: Int
    let count: Int
    let pr: PullRequest

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Text("Stop \(number) of \(count)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                RoleBadge(role: stop.role)
            }
            Text(stop.title)
                .font(.largeTitle.bold())
            fileLink
            Text(markdown(stop.explanation))
                .font(.title3)
                .lineSpacing(3)
            if let watchFor = stop.watchFor, !watchFor.isEmpty {
                WatchFor(text: watchFor)
            }
            if !stop.lines.isEmpty {
                CodeExcerpt(lines: stop.lines, language: SyntaxLanguage(path: stop.path))
            }
        }
        .textSelection(.enabled)
    }

    @ViewBuilder
    private var fileLink: some View {
        let location = stop.firstLineNumber.map { "\(stop.path):\($0)" } ?? stop.path
        if let url = pr.changesURL(path: stop.path, line: stop.firstLineNumber) {
            Link(destination: url) {
                Label(location, systemImage: "doc.text")
                    .font(.callout.monospaced())
            }
            .help("Open in the PR’s Files Changed on GitHub")
        } else {
            Label(location, systemImage: "doc.text")
                .font(.callout.monospaced())
                .foregroundStyle(.secondary)
        }
    }
}

private struct WatchFor: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "eye.fill")
                .font(.title3)
                .foregroundStyle(.attention)
            VStack(alignment: .leading, spacing: 4) {
                Text("Watch For").font(.headline)
                Text(markdown(text))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.attention.opacity(0.1), in: .rect(cornerRadius: 10))
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 10)
                .fill(Color.attention)
                .frame(width: 4)
        }
    }
}

/// Lines from the diff, with added lines in blue marked + and removed lines in
/// orange marked −, so the difference doesn't rest on red and green.
private struct CodeExcerpt: View {
    let lines: [PRWalkthrough.Line]
    let language: SyntaxLanguage?

    private var texts: [AttributedString] {
        guard let language else { return lines.map { AttributedString($0.text) } }
        return SyntaxHighlighter(language: language).highlight(lines.map { ($0.kind.side, $0.text) })
    }

    var body: some View {
        let texts = texts
        VStack(alignment: .leading, spacing: 0) {
            ForEach(lines.indices, id: \.self) { index in
                CodeLine(line: lines[index], text: texts[index])
            }
        }
        .padding(.vertical, 8)
        .font(.system(.callout, design: .monospaced))
        .background(.background.secondary)
        .clipShape(.rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10).strokeBorder(.separator)
        }
    }
}

private struct CodeLine: View {
    let line: PRWalkthrough.Line
    let text: AttributedString

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(line.number.map(String.init) ?? " ")
                .foregroundStyle(.tertiary)
                .frame(width: 44, alignment: .trailing)
                .padding(.trailing, 10)
            Text(marker)
                .fontWeight(.bold)
                .foregroundStyle(tint ?? .secondary)
                .frame(width: 18, alignment: .leading)
            Text(line.text.isEmpty ? AttributedString(" ") : text)
                .padding(.trailing, 12)
        }
        .padding(.vertical, 1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((tint ?? .clear).opacity(0.14))
        .overlay(alignment: .leading) {
            if let tint {
                Rectangle().fill(tint).frame(width: 3)
            }
        }
    }

    private var marker: String {
        switch line.kind {
        case .added: "+"
        case .removed: "−"
        case .context: " "
        }
    }

    private var tint: Color? {
        switch line.kind {
        case .added: .positive
        case .removed: .attention
        case .context: nil
        }
    }
}

private extension PRWalkthrough.Kind {
    var side: DiffSide {
        switch self {
        case .added: .added
        case .removed: .removed
        case .context: .both
        }
    }
}

private struct RoleBadge: View {
    let role: PRWalkthrough.Role

    var body: some View {
        RoleLabel(role: role)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(role.tint.opacity(0.15), in: .capsule)
    }
}

private struct RoleLabel: View {
    let role: PRWalkthrough.Role

    var body: some View {
        Label(role.title, systemImage: role.symbol)
            .foregroundStyle(role.tint)
    }
}

private extension PRWalkthrough.Role {
    var title: String {
        switch self {
        case .entryPoint: String(localized: "Entry point")
        case .coreLogic: String(localized: "Core logic")
        case .data: String(localized: "Data")
        case .userInterface: String(localized: "User interface")
        case .integration: String(localized: "Integration")
        case .tests: String(localized: "Tests")
        case .configuration: String(localized: "Configuration")
        }
    }

    var symbol: String {
        switch self {
        case .entryPoint: "arrow.right.circle.fill"
        case .coreLogic: "gearshape.2.fill"
        case .data: "cylinder.split.1x2.fill"
        case .userInterface: "macwindow"
        case .integration: "point.3.connected.trianglepath.dotted"
        case .tests: "checkmark.diamond.fill"
        case .configuration: "slider.horizontal.3"
        }
    }

    var tint: Color {
        switch self {
        case .entryPoint: .blue
        case .coreLogic: .indigo
        case .data: .teal
        case .userInterface: .purple
        case .integration: .orange
        case .tests: .pink
        case .configuration: .gray
        }
    }
}
