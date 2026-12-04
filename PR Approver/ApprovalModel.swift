import Foundation
import Observation

struct RepositoryGroup: Identifiable {
    let repository: String
    let prs: [PullRequest]

    var id: String { repository }
}

nonisolated enum Involvement: CaseIterable {
    case reviewRequested, authored, participating

    var title: String {
        switch self {
        case .reviewRequested: "Granskning begärd"
        case .authored: "Skapade av mig"
        case .participating: "Deltar i"
        }
    }
}

struct InvolvementGroup: Identifiable {
    let involvement: Involvement
    let prs: [PullRequest]

    var id: Involvement { involvement }
}

@Observable
final class ApprovalModel {
    private(set) var prs: [PullRequest] = []
    var selection: Set<PullRequest.ID> = []
    private(set) var isLoading = false
    private(set) var loadError: String?
    private(set) var approving: Set<PullRequest.ID> = []
    private(set) var approvalErrors: [PullRequest.ID: String] = [:]
    private(set) var involvedGroups: [InvolvementGroup] = []
    private var client: GitHubClient?

    var prsByRepository: [RepositoryGroup] {
        Dictionary(grouping: prs, by: \.repository)
            .sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
            .map { RepositoryGroup(repository: $0.key, prs: $0.value.sorted { $0.number < $1.number }) }
    }

    var involvedCount: Int {
        involvedGroups.reduce(0) { $0 + $1.prs.count }
    }

    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let client = GitHubClient(token: try await GitHubToken.load())
            self.client = client
            async let dependabot = client.fetchDependabotReviewRequested()
            async let involved = client.fetchInvolved()
            prs = try await dependabot
            involvedGroups = Self.group(try await involved, excluding: Set(prs.map(\.id)))
            selection.formIntersection(prs.map(\.id))
            approvalErrors = [:]
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    private static func group(
        _ involved: [Involvement: [PullRequest]],
        excluding shownInDependabotList: Set<PullRequest.ID>
    ) -> [InvolvementGroup] {
        var alreadyGrouped = shownInDependabotList
        return Involvement.allCases.compactMap { involvement in
            let prs = (involved[involvement] ?? [])
                .filter { alreadyGrouped.insert($0.id).inserted }
                .sorted(by: repositoryThenNumber)
            return prs.isEmpty ? nil : InvolvementGroup(involvement: involvement, prs: prs)
        }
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
                if failure == nil {
                    prs.removeAll { $0.id == id }
                    selection.remove(id)
                }
            }
        }
    }
}
