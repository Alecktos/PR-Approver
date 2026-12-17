import Foundation

struct PRSection: Identifiable {
    let title: String
    let prs: [PullRequest]

    var id: String { title }
}

extension [PRSection] {
    var prCount: Int {
        reduce(0) { $0 + $1.prs.count }
    }
}

nonisolated enum Involvement: CaseIterable {
    case reviewRequested, authored, participating

    var title: String {
        switch self {
        case .reviewRequested: String(localized: "Review Requested")
        case .authored: String(localized: "Authored by Me")
        case .participating: String(localized: "Participating")
        }
    }
}

enum ApprovalFilter: String, CaseIterable {
    case notApproved, approved

    var title: String {
        switch self {
        case .notApproved: String(localized: "Not Approved by Me")
        case .approved: String(localized: "Approved by Me")
        }
    }
}
