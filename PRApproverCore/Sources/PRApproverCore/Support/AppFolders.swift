import Foundation

extension URL {
    public static var appSupportFolder: URL {
        applicationSupportDirectory.appending(path: appFolderName, directoryHint: .isDirectory)
    }

    static var appCachesFolder: URL {
        cachesDirectory.appending(path: appFolderName, directoryHint: .isDirectory)
    }

    private static var appFolderName: String {
        Bundle.main.bundleIdentifier ?? "PR Approver"
    }
}
