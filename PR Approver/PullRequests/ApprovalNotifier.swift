import AppKit
import PRApproverCore
import UserNotifications

/// Notifies the user when someone approves one of their PRs. The approvers
/// already notified about are saved, so restarting the app doesn't repeat a
/// notification, and the approvals that exist the first time it runs are
/// recorded without notifying.
final class ApprovalNotifier: NSObject {
    private var notifiedApprovers: [PullRequest.ID: Set<String>]?

    private static let archive = URL.appSupportFolder.appending(path: "notified-approvals.json")
    nonisolated private static let urlKey = "url"

    override init() {
        notifiedApprovers = try? JSONDecoder().decode(
            [PullRequest.ID: Set<String>].self, from: Data(contentsOf: Self.archive)
        )
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func notifyAboutNewApprovals(on authoredPRs: [PullRequest]) {
        let current = Dictionary(uniqueKeysWithValues: authoredPRs.map { ($0.id, Set($0.approvedBy)) })
        if let notified = notifiedApprovers {
            for pr in authoredPRs {
                let newApprovers = pr.approvedBy.filter { !(notified[pr.id]?.contains($0) ?? false) }
                if !newApprovers.isEmpty {
                    post(newApprovers, approved: pr)
                }
            }
        }
        guard current != notifiedApprovers else { return }
        notifiedApprovers = current
        save()
    }

    private func post(_ approvers: [String], approved pr: PullRequest) {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Approved by \(approvers.formatted(.list(type: .and)))")
        content.subtitle = pr.repository
        content.body = pr.title
        content.sound = .default
        content.userInfo = [Self.urlKey: pr.url.absoluteString]
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        Task {
            let center = UNUserNotificationCenter.current()
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            try? await center.add(request)
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: Self.archive.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(notifiedApprovers).write(to: Self.archive, options: .atomic)
        } catch {
            print("Couldn’t save notified approvals: \(error)")
        }
    }
}

extension ApprovalNotifier: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard let link = response.notification.request.content.userInfo[Self.urlKey] as? String,
            let url = URL(string: link)
        else { return }
        NSWorkspace.shared.open(url)
    }
}
