import Foundation
import Observation
import PRApproverCore

@Observable
final class PRList {
    private(set) var prs: [PullRequest] = []
    var selection: Set<PullRequest.ID> = []
    private(set) var isLoading = false
    private var hasLoaded = false
    private(set) var lastSynced: Date?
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
    let fixes: PRFixes
    let worktrees: PRWorktrees
    let worktreeCleaner: WorktreeCleaner
    private let approvalNotifier: ApprovalNotifier
    private var completedApprovals = 0
    private var client: GitHubClient?
    private var autoRefresh: Task<Void, Never>?

    private static let autoRefreshInterval = Duration.seconds(60)

    init(
        reviews: PRReviews = PRReviews(),
        walkthroughs: PRWalkthroughs = PRWalkthroughs(),
        chats: PRChats = PRChats(),
        approvalNotifier: ApprovalNotifier = ApprovalNotifier()
    ) {
        self.reviews = reviews
        self.walkthroughs = walkthroughs
        self.chats = chats
        fixes = PRFixes(reviews: reviews)
        self.approvalNotifier = approvalNotifier
        worktrees = PRWorktrees()
        worktreeCleaner = WorktreeCleaner(worktrees: worktrees)
    }

    /// Refreshes now and then every minute, for as long as the app runs.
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

    /// False during later refreshes, which leave what's on screen in place.
    var isLoadingFirstTime: Bool { isLoading && !hasLoaded }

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
        isAwaitingMyApproval(pr) && pr.checks != .failure && !pr.awaitsRequestedChanges && !approving.contains(pr.id)
    }

    private func isDependabot(_ pr: PullRequest) -> Bool {
        prs.contains { $0.id == pr.id }
    }

    func refresh() async {
        isLoading = true
        defer {
            isLoading = false
            hasLoaded = true
        }
        let approvalsBeforeFetch = completedApprovals
        do {
            let fetched = if let demo = Demo.pullRequests { demo } else { try await fetch() }
            // The answer may predate the approval, and would list the PR as not approved again.
            guard completedApprovals == approvalsBeforeFetch else { return }
            let previouslyListed = listedPRs
            prs = fetched.dependabot
            let awaitingApproval = Set(prs.map(\.id))
            dependabotApprovedByMe = fetched.dependabotApprovedByMe.filter { !awaitingApproval.contains($0.id) }
            approvedByMe = fetched.approvedByMe
            let involvement = fetched.involved
            involvedGroups = Self.group(involvement, excluding: awaitingApproval.union(approvedByMe.map(\.id)))
            selection.formIntersection(listedIDs)
            reviews.keepOnly(listedIDs)
            walkthroughs.keepOnly(listedIDs)
            chats.keepOnly(listedIDs)
            fixes.keepOnly(listedIDs)
            let authored = involvement[.authored] ?? []
            authoredByMe = Set(authored.map(\.id))
            approvalNotifier.notifyAboutNewApprovals(on: authored)
            reviews.reviewNew(involvedGroups.flatMap(\.prs).filter { !authoredByMe.contains($0.id) })
            approvalErrors = approvalErrors.filter { id, _ in pullRequest(id) == previouslyListed.first { $0.id == id } }
            loadError = nil
            lastSynced = .now
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func fetch() async throws -> FetchedPRs {
        let client = GitHubClient(token: try await GitHubToken.load())
        self.client = client
        async let dependabot = client.fetchDependabotReviewRequested()
        async let involved = client.fetchInvolved()
        async let approved = client.fetchApprovedByMe()
        async let dependabotApproved = client.fetchDependabotApprovedByMe()
        return try await FetchedPRs(
            dependabot: dependabot, involved: involved, approvedByMe: approved, dependabotApprovedByMe: dependabotApproved
        )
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

    /// The PRs that `approve` would approve: never one with failing
    /// CI or waiting for changes I requested, and only Dependabot PRs when
    /// there are several.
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
                    completedApprovals += 1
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

/// The lists of PRs that one refresh fetches.
struct FetchedPRs {
    let dependabot: [PullRequest]
    let involved: [Involvement: [PullRequest]]
    let approvedByMe: [PullRequest]
    let dependabotApprovedByMe: [PullRequest]
}
