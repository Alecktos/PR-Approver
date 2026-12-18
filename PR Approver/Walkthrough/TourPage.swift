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
