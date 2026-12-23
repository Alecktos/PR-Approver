import Foundation

/// A process that can still be recognised after macOS has given its ID to another one.
nonisolated struct RunningProcess: Codable, Equatable, Sendable {
    let id: pid_t
    let startedAt: Date

    static let current = RunningProcess(id: getpid())

    /// Nil when there's no such process.
    init?(id: pid_t) {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(id, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        self.id = id
        startedAt = Date(timeIntervalSince1970: TimeInterval(info.pbi_start_tvsec))
    }

    init(id: pid_t, startedAt: Date) {
        self.id = id
        self.startedAt = startedAt
    }

    var isRunning: Bool {
        RunningProcess(id: id) == self
    }
}
