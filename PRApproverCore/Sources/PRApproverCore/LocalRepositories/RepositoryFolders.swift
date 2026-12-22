import Foundation

/// The folders the user keeps git repositories in, chosen in the app's settings.
public enum RepositoryFolders {
    private static let storageKey = "repositoryFolders"

    public static var chosen: [URL] {
        get {
            (UserDefaults.standard.stringArray(forKey: storageKey) ?? []).map { URL(filePath: $0, directoryHint: .isDirectory) }
        }
        set {
            UserDefaults.standard.set(newValue.map { $0.path(percentEncoded: false) }, forKey: storageKey)
        }
    }
}
