import Foundation

/// The host and repository that a git remote's URL points to.
nonisolated struct RemoteAddress: Equatable, Sendable {
    let host: String
    let repository: String

    /// Reads both URLs, such as `https://github.com/owner/name.git`, and the
    /// short SSH form `git@github.com:owner/name.git`.
    init?(_ remote: String) {
        let host: String?
        let path: String
        if remote.contains("://") {
            guard let components = URLComponents(string: remote) else { return nil }
            host = components.host
            path = components.path
        } else {
            let parts = remote.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { return nil }
            host = parts[0].split(separator: "@").last.map(String.init)
            path = String(parts[1])
        }
        let repository = path.trimmingCharacters(in: ["/"]).replacing(/\.git$/, with: "")
        guard let host, !host.isEmpty, !repository.isEmpty else { return nil }
        self.host = host.lowercased()
        self.repository = repository.lowercased()
    }

    func isRepository(of pr: PullRequest) -> Bool {
        guard let prHost = pr.url.host()?.lowercased() else { return false }
        return repository == pr.repository.lowercased() && isHost(prHost)
    }

    /// GitHub also takes SSH on `ssh.github.com`, and people with several
    /// accounts name SSH hosts such as `github.com-work` in their SSH settings.
    private func isHost(_ name: String) -> Bool {
        host == name || host == "ssh.\(name)" || host.hasPrefix("\(name)-")
    }
}
