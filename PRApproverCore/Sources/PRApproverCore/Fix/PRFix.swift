/// A change to a pull request's code that Claude made for one of its findings.
public nonisolated struct PRFix: Sendable {
    /// What Claude changed and why, or why it changed nothing.
    public let summary: String
    public let commitMessage: String
    /// The files it changes, without the PR's own changes.
    public let files: [ChangedFile]
}
