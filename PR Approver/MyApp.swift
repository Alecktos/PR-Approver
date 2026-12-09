import Sparkle
import SwiftUI

@main struct MyApp: App {
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )
    @State private var reviews = PRReviews()

    var body: some Scene {
        WindowGroup {
            ContentView(reviews: reviews)
        }
        .commands {
            CommandGroup(after: .appInfo) {
                CheckForUpdatesButton(updater: updaterController.updater)
            }
        }
    }
}
