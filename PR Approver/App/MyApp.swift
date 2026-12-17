import PRApproverCore
import Sparkle
import SwiftUI

@main struct MyApp: App {
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )
    @State private var model = PRList(reviews: PRReviews(), walkthroughs: PRWalkthroughs(), chats: PRChats(), approvalNotifier: ApprovalNotifier())

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
        }
        .commands {
            CommandGroup(after: .appInfo) {
                CheckForUpdatesButton(updater: updaterController.updater)
            }
        }

        WindowGroup("Code Walkthrough", id: WalkthroughWindow.id, for: PullRequest.ID.self) { $pr in
            WalkthroughWindow(pr: pr, model: model)
        }
        .defaultSize(width: 1100, height: 760)

        WindowGroup("Explore Changes", id: ChangesWindow.id, for: PullRequest.ID.self) { $pr in
            ChangesWindow(pr: pr, model: model)
        }
        .defaultSize(width: 720, height: 760)

        Settings {
            LanguageSettings()
        }
    }
}
