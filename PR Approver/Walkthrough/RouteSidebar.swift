import PRApproverCore
import SwiftUI

struct RouteSidebar: View {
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
