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

@Observable
final class ApprovalModel {
    private(set) var prs: [PullRequest] = []
    var selection: Set<PullRequest.ID> = []
    private(set) var isLoading = false
    private(set) var loadError: String?
    private(set) var approving: Set<PullRequest.ID> = []
    private(set) var approvalErrors: [PullRequest.ID: String] = [:]
    private(set) var involvedGroups: [PRSection] = []
    private(set) var approvedByMe: [PullRequest] = []
    private(set) var dependabotApprovedByMe: [PullRequest] = []
    private var authoredByMe: Set<PullRequest.ID> = []
    let reviews: PRReviews
    let walkthroughs: PRWalkthroughs
    let chats: PRChats
    private let approvalNotifier: ApprovalNotifier
    private var client: GitHubClient?
    private var autoRefresh: Task<Void, Never>?

    private static let autoRefreshInterval = Duration.seconds(5 * 60)

    init(reviews: PRReviews, walkthroughs: PRWalkthroughs, chats: PRChats, approvalNotifier: ApprovalNotifier) {
        self.reviews = reviews
        self.walkthroughs = walkthroughs
        self.chats = chats
        self.approvalNotifier = approvalNotifier
    }

    /// Refreshes now and then every few minutes, for as long as the app runs.
    func startAutoRefresh() {
        guard autoRefresh == nil else { return }
        autoRefresh = Task {
            while !Task.isCancelled {
                if !isLoading {
                    await refresh()
                }
                try? await Task.sleep(for: Self.autoRefreshInterval)
            }
        }
    }

    func sections(_ list: PRListKind, _ filter: ApprovalFilter) -> [PRSection] {
        switch (list, filter) {
        case (.dependabot, .notApproved): Self.sectionsByRepository(prs)
        case (.dependabot, .approved): Self.sectionsByRepository(dependabotApprovedByMe)
        case (.involved, .notApproved): involvedGroups
        case (.involved, .approved): Self.sectionsByRepository(approvedByMe)
        }
    }

    var approvableDependabotPRs: [PullRequest] {
        prs.filter(canApprove)
    }

    /// Whether the PR is listed as not approved by me, and isn't mine: GitHub
    /// doesn't let authors approve their own PRs.
    func isAwaitingMyApproval(_ pr: PullRequest) -> Bool {
        isDependabot(pr) || (involvedGroups.contains { $0.prs.contains { $0.id == pr.id } } && !authoredByMe.contains(pr.id))
    }

    func canApprove(_ pr: PullRequest) -> Bool {
        isAwaitingMyApproval(pr) && pr.checks != .failure && !approving.contains(pr.id)
    }

    private func isDependabot(_ pr: PullRequest) -> Bool {
        prs.contains { $0.id == pr.id }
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
            approvedByMe = try await approved
            let involvement = try await involved
            involvedGroups = Self.group(involvement, excluding: awaitingApproval.union(approvedByMe.map(\.id)))
            selection.formIntersection(listedIDs)
            reviews.keepOnly(listedIDs)
            walkthroughs.keepOnly(listedIDs)
            chats.keepOnly(listedIDs)
            let authored = involvement[.authored] ?? []
            authoredByMe = Set(authored.map(\.id))
            approvalNotifier.notifyAboutNewApprovals(on: authored)
            reviews.reviewNew(involvedGroups.flatMap(\.prs).filter { !authoredByMe.contains($0.id) })
            approvalErrors = [:]
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    func pullRequest(_ id: PullRequest.ID) -> PullRequest? {
        listedPRs.first { $0.id == id }
    }

    private var listedPRs: [PullRequest] {
        prs + dependabotApprovedByMe + approvedByMe + involvedGroups.flatMap(\.prs)
    }

    private var listedIDs: Set<PullRequest.ID> {
        Set(listedPRs.map(\.id))
    }

    private static func group(
        _ involved: [Involvement: [PullRequest]],
        excluding listedElsewhere: Set<PullRequest.ID>
    ) -> [PRSection] {
        var alreadyGrouped = listedElsewhere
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

    /// The PRs that `approve` would approve: never one with failing CI, and
    /// only Dependabot PRs when there are several.
    func approvable(_ candidates: [PullRequest]) -> [PullRequest] {
        let approvable = candidates.filter(canApprove)
        return approvable.count == 1 ? approvable : approvable.filter(isDependabot)
    }

    func approve(_ candidates: [PullRequest]) async {
        guard let client else { return }
        let targets = approvable(candidates)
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
                    moveToApprovedByMe(id)
                }
            }
        }
    }

    private func moveToApprovedByMe(_ id: PullRequest.ID) {
        selection.remove(id)
        if let index = prs.firstIndex(where: { $0.id == id }) {
            dependabotApprovedByMe.append(prs.remove(at: index))
        } else if let pr = involvedGroups.flatMap(\.prs).first(where: { $0.id == id }) {
            involvedGroups = involvedGroups.compactMap { section in
                let remaining = section.prs.filter { $0.id != id }
                return remaining.isEmpty ? nil : PRSection(title: section.title, prs: remaining)
            }
            approvedByMe.append(pr)
        }
    }
}
