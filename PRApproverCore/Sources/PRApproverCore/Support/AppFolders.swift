import Foundation

extension URL {
    public static var appSupportFolder: URL {
        #if DEBUG
            if DemoData.isOn { return DemoData.folder }
        #endif
        return applicationSupportDirectory.appending(path: appFolderName, directoryHint: .isDirectory)
    }

    nonisolated static var appCachesFolder: URL {
        cachesDirectory.appending(path: appFolderName, directoryHint: .isDirectory)
    }

    private nonisolated static var appFolderName: String {
        Bundle.main.bundleIdentifier ?? "PR Approver"
    }
}
