import AppKit
import PRApproverCore

/// Launched with `-DemoMode YES`, a debug build shows made-up PRs, reviews and a
/// walkthrough instead of the user's own, for screenshots of the app. It never
/// calls GitHub or Claude. `scripts/screenshots.sh` launches it this way.
/// In a release build every answer here is nil.
enum Demo {
    /// What the app shows when it opens, given as `-DemoScreen <name>`.
    enum Screen: String {
        case dependabot, review, walkthrough, changes, fix
    }

    static var screen: Screen? {
        #if DEBUG
            guard DemoData.isOn else { return nil }
            return UserDefaults.standard.string(forKey: "DemoScreen").flatMap(Screen.init) ?? .review
        #else
            return nil
        #endif
    }

    static var pullRequests: FetchedPRs? {
        #if DEBUG
            guard DemoData.isOn else { return nil }
            return FetchedPRs(
                dependabot: DemoData.dependabot, involved: DemoData.involved, approvedByMe: DemoData.approvedByMe,
                dependabotApprovedByMe: DemoData.dependabotApprovedByMe
            )
        #else
            return nil
        #endif
    }

    /// The PR the demo's review, walkthrough and chat are about.
    static var featuredPR: PullRequest.ID? {
        #if DEBUG
            DemoData.isOn ? DemoData.featured.id : nil
        #else
            nil
        #endif
    }

    /// A fix that's ready to push, for one of the featured PR's findings.
    static var fix: (pr: PullRequest.ID, review: PRReview, finding: Int, fix: PRFix)? {
        #if DEBUG
            guard DemoData.isOn, let review = DemoData.featuredReview else { return nil }
            return (DemoData.featured.id, review, DemoData.fixedFinding, DemoData.fix)
        #else
            return nil
        #endif
    }

    static func changedFiles(of pr: PullRequest) -> [ChangedFile]? {
        #if DEBUG
            DemoData.isOn ? DemoData.changedFiles(of: pr) : nil
        #else
            nil
        #endif
    }

    /// The lines the demo's chat asks about.
    static var pickedLines: PRChat.Lines? {
        #if DEBUG
            DemoData.isOn ? DemoData.pickedLines : nil
        #else
            nil
        #endif
    }

    /// How long the walkthrough stays on each page before moving on by itself,
    /// given in seconds as `-DemoTourInterval <seconds>`.
    static var tourInterval: Duration? {
        #if DEBUG
            let seconds = UserDefaults.standard.double(forKey: "DemoTourInterval")
            return DemoData.isOn && seconds > 0 ? .seconds(seconds) : nil
        #else
            return nil
        #endif
    }

    /// Gives each window the same size on every run, so screenshots line up,
    /// in the appearance given as `-DemoAppearance light` or `dark`, and
    /// without the focus ring that keyboard navigation would draw.
    static func arrangeWindows() {
        switch UserDefaults.standard.string(forKey: "DemoAppearance") {
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        default: break
        }
        NSApp.activate()
        for window in NSApp.windows where window.isVisible {
            let identifier = window.identifier?.rawValue ?? ""
            let size =
                if identifier.hasPrefix(WalkthroughWindow.id) {
                    CGSize(width: 1180, height: 780)
                } else if identifier.hasPrefix(FixWindow.id) {
                    CGSize(width: 900, height: 640)
                } else if identifier.hasPrefix(ChangesWindow.id) {
                    CGSize(width: 1500, height: 820)
                } else {
                    CGSize(width: 1180, height: 640)
                }
            window.setContentSize(size)
            window.center()
            window.makeFirstResponder(nil)
        }
    }
}
