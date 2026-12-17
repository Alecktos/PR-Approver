import Foundation

/// How the user is involved in a pull request, as GitHub's search can tell.
public nonisolated enum Involvement: CaseIterable, Sendable {
    case reviewRequested, authored, participating
}
