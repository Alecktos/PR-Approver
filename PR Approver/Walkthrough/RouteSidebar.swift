import PRApproverCore
import SwiftUI

struct RouteSidebar: View {
    let walkthrough: PRWalkthrough
    let pages: [TourPage]
    let position: Int
    /// While the developer looks for something with Find, the positions of the pages that show it.
    let matchingPositions: Set<Int>?
    let select: (Int) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(heading)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 14)
                ForEach(pages.indices, id: \.self) { index in
                    row(for: pages[index], at: index)
                        .opacity(matchingPositions?.contains(index) == false ? 0.35 : 1)
                }
            }
            .padding(20)
        }
        .background(.background.secondary)
    }

    private var heading: String {
        guard let matchingPositions else { return String(localized: "Flows") }
        return String(localized: "Found on \(matchingPositions.count) pages")
    }

    @ViewBuilder
    private func row(for page: TourPage, at index: Int) -> some View {
        let isLast = index == pages.count - 1
        switch page {
        case .overview:
            RouteRow(position: index, current: position, isLast: isLast, select: select) {
                Text("Overview").font(.headline)
                Text("\(walkthrough.flows.count) flows").foregroundStyle(.secondary)
            } marker: {
                Image(systemName: "flag.fill").font(.caption.bold())
            }
        case .flow(let flow):
            RouteRow(position: index, current: position, isLast: isLast, select: select) {
                Text("Flow \(flow + 1)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                FindableText(walkthrough.flows[flow].title).font(.headline)
            } marker: {
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill").font(.caption.bold())
            }
        case .step(let flow, let step):
            let current = walkthrough.flows[flow].steps[step]
            RouteRow(position: index, current: position, isLast: isLast, select: select) {
                FindableText(current.title).font(.headline)
                RoleLabel(role: current.role).font(.caption)
                FindableText(current.path.fileName)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            } marker: {
                Text("\(step + 1)").font(.callout.weight(.bold).monospacedDigit())
            }
        }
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
        Button {
            select(position)
        } label: {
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
