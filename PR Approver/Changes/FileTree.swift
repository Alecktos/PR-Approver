import PRApproverCore
import SwiftUI

struct FileTree: View {
    let files: [ChangedFile]
    @Binding var selection: String?

    var body: some View {
        List(selection: $selection) {
            Section {
                TreeRows(nodes: FileTreeNode.tree(of: files))
            } header: {
                Text("\(files.count) changed files")
            }
        }
    }
}

private struct TreeRows: View {
    let nodes: [FileTreeNode]

    var body: some View {
        ForEach(nodes) { node in
            if let children = node.children {
                FolderRow(node: node, children: children)
            } else if let file = node.file {
                FileRow(name: node.name, file: file)
                    .tag(file.path)
            }
        }
    }
}

private struct FolderRow: View {
    let node: FileTreeNode
    let children: [FileTreeNode]
    @State private var isExpanded = true

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            TreeRows(nodes: children)
        } label: {
            Label(node.name, systemImage: "folder")
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}

private struct FileRow: View {
    let name: String
    let file: ChangedFile

    var body: some View {
        HStack(spacing: 6) {
            Label {
                Text(name).lineLimit(1).truncationMode(.middle)
            } icon: {
                Image(systemName: file.status.symbol)
            }
            .help(file.status.description)
            Spacer(minLength: 4)
            ChangeCounts(file: file)
                .font(.caption.monospacedDigit())
        }
    }
}

/// Added lines in blue marked +, and removed lines in orange marked −.
struct ChangeCounts: View {
    let file: ChangedFile

    var body: some View {
        HStack(spacing: 4) {
            if file.additions > 0 {
                Text(verbatim: "+\(file.additions)").foregroundStyle(.positive)
            }
            if file.deletions > 0 {
                Text(verbatim: "−\(file.deletions)").foregroundStyle(.attention)
            }
        }
    }
}

extension ChangedFile.Status {
    fileprivate var symbol: String {
        switch self {
        case .added: "plus.square"
        case .removed: "minus.square"
        case .modified: "square.and.pencil"
        case .renamed: "arrow.right.square"
        case .other: "doc"
        }
    }

    fileprivate var description: String {
        switch self {
        case .added: String(localized: "Added")
        case .removed: String(localized: "Deleted")
        case .modified: String(localized: "Modified")
        case .renamed: String(localized: "Renamed")
        case .other: String(localized: "Changed")
        }
    }
}
