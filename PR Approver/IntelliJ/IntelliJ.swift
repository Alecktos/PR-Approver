import AppKit

/// The user's IntelliJ IDEA, of whichever edition is installed.
enum IntelliJ {
    private static let bundleIDs = ["com.jetbrains.intellij", "com.jetbrains.intellij.ce", "com.jetbrains.intellij-EAP"]

    private static var app: URL? {
        bundleIDs.lazy.compactMap(NSWorkspace.shared.urlForApplication(withBundleIdentifier:)).first
    }

    static var isInstalled: Bool { app != nil }

    static var isRunning: Bool {
        bundleIDs.contains { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
    }

    static func open(_ project: URL) async throws {
        guard let app else { throw CocoaError(.fileNoSuchFile) }
        try await NSWorkspace.shared.open([project], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
}
