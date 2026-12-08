import Combine
import Sparkle
import SwiftUI

struct CheckForUpdatesButton: View {
    private let updater: SPUUpdater
    @ObservedObject private var availability: UpdateCheckAvailability

    init(updater: SPUUpdater) {
        self.updater = updater
        availability = UpdateCheckAvailability(updater: updater)
    }

    var body: some View {
        Button("Sök efter uppdateringar…", action: updater.checkForUpdates)
            .disabled(!availability.canCheckForUpdates)
    }
}

private final class UpdateCheckAvailability: ObservableObject {
    @Published private(set) var canCheckForUpdates = false

    init(updater: SPUUpdater) {
        updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheckForUpdates)
    }
}
