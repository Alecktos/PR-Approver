import Foundation
import PRApproverCore

struct PRSection: Identifiable {
    let title: String
    let prs: [PullRequest]

    var id: String { title }
}

extension [PRSection] {
    var prCount: Int {
        reduce(0) { $0 + $1.prs.count }
    }

    /// The sections with only their PRs that match the query, leaving out any left empty.
    func matching(_ query: SearchQuery) -> [PRSection] {
        guard !query.isEmpty else { return self }
        return compactMap { section in
            let prs = section.prs.filter { $0.matches(query) }
            return prs.isEmpty ? nil : PRSection(title: section.title, prs: prs)
        }
    }
}

extension Involvement {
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
