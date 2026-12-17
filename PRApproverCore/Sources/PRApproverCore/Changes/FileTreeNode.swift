import Foundation

/// A folder or file in the tree of changed files. Folders with a single
/// subfolder are merged into one row, as GitHub does.
public nonisolated struct FileTreeNode: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let file: ChangedFile?
    public let children: [FileTreeNode]?

    public static func tree(of files: [ChangedFile]) -> [FileTreeNode] {
        nodes(for: files.map { ($0.path.split(separator: "/"), $0) }, under: "")
    }

    private static func nodes(for entries: [(components: [Substring], file: ChangedFile)], under folder: String) -> [FileTreeNode] {
        let byFirstComponent = Dictionary(grouping: entries) { String($0.components[0]) }
        let nodes = byFirstComponent.map { name, entries -> FileTreeNode in
            let path = folder + name
            if entries.count == 1, entries[0].components.count == 1 {
                return FileTreeNode(id: path, name: name, file: entries[0].file, children: nil)
            }
            let children = nodes(for: entries.map { (Array($0.components.dropFirst()), $0.file) }, under: path + "/")
            return FileTreeNode(id: path, name: name, file: nil, children: children).mergingSingleSubfolder()
        }
        return nodes.sorted { first, second in
            guard (first.file == nil) == (second.file == nil) else { return first.file == nil }
            return first.name.lowercased() < second.name.lowercased()
        }
    }

    private func mergingSingleSubfolder() -> FileTreeNode {
        guard let children, children.count == 1, let only = children.first, only.file == nil else { return self }
        return FileTreeNode(id: only.id, name: "\(name)/\(only.name)", file: nil, children: only.children)
    }
}
