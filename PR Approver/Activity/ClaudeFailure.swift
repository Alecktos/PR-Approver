import PRApproverCore

/// Why Claude couldn't finish, and what it did and wrote before that.
struct ClaudeFailure {
    let message: String
    let activity: ClaudeActivity?
}
