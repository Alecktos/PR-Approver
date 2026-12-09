import Foundation
import Observation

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
        case .reviewRequested: "Review Requested"
        case .authored: "Authored by Me"
        case .participating: "Participating"
        }
    }
}

@Observable
final class ApprovalModel {
    private(set) var prs: [PullRequest] = []
    var selection: Set<PullRequest.ID> = []
    private(set) var isLoading = false
    private(set) var loadError: String?
    private(set) var approving: Set<PullRequest.ID> = []
    private(set) var approvalErrors: [PullRequest.ID: String] = [:]
    private(set) var involvedGroups: [PRSection] = []
    private(set) var approvedByMe: [PRSection] = []
    private(set) var dependabotApprovedByMe: [PullRequest] = []
    private var client: GitHubClient?

    var dependabotSections: [PRSection] {
        let awaitingMerge = dependabotApprovedByMe.sorted(by: Self.repositoryThenNumber)
        return Self.sectionsByRepository(prs)
            + (awaitingMerge.isEmpty ? [] : [PRSection(title: "Approved, Awaiting Merge", prs: awaitingMerge)])
    }

    var selectionAwaitingApproval: Set<PullRequest.ID> {
        selection.filter(isAwaitingApproval)
    }

    func isAwaitingApproval(_ id: PullRequest.ID) -> Bool {
        prs.contains { $0.id == id }
    }

    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let client = GitHubClient(token: try await GitHubToken.load())
            self.client = client
            async let dependabot = client.fetchDependabotReviewRequested()
            async let involved = client.fetchInvolved()
            async let approved = client.fetchApprovedByMe()
            async let dependabotApproved = client.fetchDependabotApprovedByMe()
            prs = try await dependabot
            let awaitingApproval = Set(prs.map(\.id))
            dependabotApprovedByMe = try await dependabotApproved.filter { !awaitingApproval.contains($0.id) }
            involvedGroups = Self.group(try await involved, excluding: awaitingApproval)
            approvedByMe = Self.sectionsByRepository(try await approved)
            selection.formIntersection(awaitingApproval.union(dependabotApprovedByMe.map(\.id)))
            approvalErrors = [:]
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    private static func group(
        _ involved: [Involvement: [PullRequest]],
        excluding shownInDependabotList: Set<PullRequest.ID>
    ) -> [PRSection] {
        var alreadyGrouped = shownInDependabotList
        return Involvement.allCases.compactMap { involvement in
            let prs = (involved[involvement] ?? [])
                .filter { alreadyGrouped.insert($0.id).inserted }
                .sorted(by: repositoryThenNumber)
            return prs.isEmpty ? nil : PRSection(title: involvement.title, prs: prs)
        }
    }

    private static func sectionsByRepository(_ prs: [PullRequest]) -> [PRSection] {
        Dictionary(grouping: prs, by: \.repository)
            .sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
            .map { PRSection(title: $0.key, prs: $0.value.sorted { $0.number < $1.number }) }
    }

    nonisolated private static func repositoryThenNumber(_ lhs: PullRequest, _ rhs: PullRequest) -> Bool {
        switch lhs.repository.localizedStandardCompare(rhs.repository) {
        case .orderedAscending: true
        case .orderedDescending: false
        case .orderedSame: lhs.number < rhs.number
        }
    }

    func approveAll() async {
        await approve(Set(prs.map(\.id)))
    }

    func approve(_ ids: Set<PullRequest.ID>) async {
        guard let client else { return }
        let targets = prs.filter { ids.contains($0.id) && !approving.contains($0.id) }
        approving.formUnion(targets.map(\.id))

        await withTaskGroup(of: (PullRequest.ID, String?).self) { group in
            for pr in targets {
                group.addTask {
                    do {
                        try await client.approve(pr)
                        return (pr.id, nil)
                    } catch {
                        return (pr.id, error.localizedDescription)
                    }
                }
            }
            for await (id, failure) in group {
                approving.remove(id)
                approvalErrors[id] = failure
                if failure == nil, let index = prs.firstIndex(where: { $0.id == id }) {
                    dependabotApprovedByMe.append(prs.remove(at: index))
                    selection.remove(id)
                }
            }
        }
    }
}
