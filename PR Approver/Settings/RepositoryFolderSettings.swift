import PRApproverCore
import SwiftUI
import UniformTypeIdentifiers

/// Chooses the folders where the app looks for clones of PRs' repositories.
struct RepositoryFolderSettings: View {
    @State private var folders = RepositoryFolders.chosen
    @State private var isAdding = false

    var body: some View {
        Section {
            ForEach(folders, id: \.self) { folder in
                RepositoryFolderRow(folder: folder) { folders.removeAll { $0 == folder } }
            }
            Button("Add Folder…") { isAdding = true }
                .fileImporter(isPresented: $isAdding, allowedContentTypes: [.folder], allowsMultipleSelection: true) { result in
                    add((try? result.get()) ?? [])
                }
        } header: {
            Text("Repository Folders")
        } footer: {
            Text(
                "When a PR’s repository is in one of these folders, Claude reads the newest code from its remote in a temporary worktree. Your branches and files stay as they are. Otherwise Claude reads the code on GitHub."
            )
            .foregroundStyle(.secondary)
        }
        .onChange(of: folders) { RepositoryFolders.chosen = folders }
    }

    private func add(_ picked: [URL]) {
        let new = picked.map { URL(filePath: $0.path(percentEncoded: false), directoryHint: .isDirectory) }
        folders += new.filter { !folders.contains($0) }
    }
}

private struct RepositoryFolderRow: View {
    let folder: URL
    let remove: () -> Void

    private var path: String {
        folder.path(percentEncoded: false)
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Label((path as NSString).abbreviatingWithTildeInPath, systemImage: "folder")
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(path)
                if !FileManager.default.fileExists(atPath: path) {
                    Label("Folder not found", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.attention)
                }
            }
            Spacer()
            Button("Remove Folder", systemImage: "minus.circle", action: remove)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Remove Folder")
        }
    }
}
