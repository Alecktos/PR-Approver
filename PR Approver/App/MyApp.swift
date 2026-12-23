import PRApproverCore
import Sparkle
import SwiftUI

@main struct MyApp: App {
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: Self.updatesItself,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )
    @State private var prList = PRList()

    /// A debug build would replace itself with the latest release, which macOS
    /// then stops Xcode from building over.
    private static var updatesItself: Bool {
        #if DEBUG
            false
        #else
            true
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .environment(models: prList)
        .commands {
            CommandGroup(after: .appInfo) {
                CheckForUpdatesButton(updater: updaterController.updater)
            }
            CommandGroup(before: .toolbar) {
                RefreshButton(prList: prList)
            }
            FindCommands()
        }

        WindowGroup("Code Walkthrough", id: WalkthroughWindow.id, for: PullRequest.ID.self) { $pr in
            WalkthroughWindow(pr: pr)
        }
        .environment(models: prList)
        .defaultSize(width: 1100, height: 760)

        WindowGroup("Diff", id: ChangesWindow.id, for: PullRequest.ID.self) { $pr in
            ChangesWindow(pr: pr)
        }
        .environment(models: prList)
        .defaultSize(width: 720, height: 760)

        WindowGroup("Fix", id: FixWindow.id, for: PRFixes.FixID.self) { $fix in
            FixWindow(fix: fix)
        }
        .environment(models: prList)
        .defaultSize(width: 860, height: 680)

        Settings {
            SettingsForm()
        }
        .environment(models: prList)
    }
}
