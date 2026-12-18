import Foundation
import PRApproverCore

/// A page of the walkthrough: the overview, the start of a flow, or a step on one.
enum TourPage: Hashable {
    case overview
    case flow(Int)
    case step(flow: Int, step: Int)
}

extension PRWalkthrough {
    /// The overview, then each flow followed by its steps.
    var tourPages: [TourPage] {
        [.overview]
            + flows.indices.flatMap { flow in
                [TourPage.flow(flow)] + flows[flow].steps.indices.map { TourPage.step(flow: flow, step: $0) }
            }
    }
}

extension PRWalkthrough {
    /// The text a page shows, which Find looks through.
    func texts(on page: TourPage) -> [String] {
        switch page {
        case .overview:
            [shown(overview)] + flows.flatMap { [$0.title, shown($0.story)] + $0.steps.map(\.title) }
        case .flow(let flow):
            [flows[flow].title, shown(flows[flow].story)] + flows[flow].steps.flatMap { [$0.title, $0.path.fileName] }
        case .step(let flow, let index):
            texts(of: flows[flow].steps[index]) + (flows[flow].steps.dropFirst(index + 1).first.map { [$0.title] } ?? [])
        }
    }

    private func texts(of step: Step) -> [String] {
        [step.title, step.path, shown(step.explanation), step.watchFor.map(shown) ?? ""] + step.lines.map(\.text)
    }

    private func shown(_ markdownText: String) -> String {
        String(markdown(markdownText).characters)
    }
}
