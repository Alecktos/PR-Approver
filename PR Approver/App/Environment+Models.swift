import SwiftUI

/// Each window gets its own environment, so every scene is given the list
/// and the models it keeps.
extension Scene {
    func environment(models prList: PRList) -> some Scene {
        environment(prList)
            .environment(prList.reviews)
            .environment(prList.walkthroughs)
            .environment(prList.chats)
            .environment(prList.fixes)
            .environment(prList.worktrees)
            .environment(prList.worktreeCleaner)
    }
}

extension View {
    func environment(models prList: PRList) -> some View {
        environment(prList)
            .environment(prList.reviews)
            .environment(prList.walkthroughs)
            .environment(prList.chats)
            .environment(prList.fixes)
            .environment(prList.worktrees)
            .environment(prList.worktreeCleaner)
    }
}
