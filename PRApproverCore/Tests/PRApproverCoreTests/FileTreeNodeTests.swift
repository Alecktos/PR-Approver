import Testing

@testable import PRApproverCore

struct FileTreeNodeTests {
    let tree = FileTreeNode.tree(of: [
        .modified("src/app/verify_test.go"),
        .modified("README.md"),
        .modified("src/app/verify.go"),
        .modified("docs/guide.md"),
        .modified("src/app/main.go"),
    ])

    @Test func listsFoldersBeforeFiles() {
        #expect(tree.map(\.name) == ["docs", "src/app", "README.md"])
    }

    @Test func mergesAFolderWithASingleSubfolder() {
        let merged = tree[1]
        #expect(merged.id == "src/app")
        #expect(merged.children?.map(\.id) == ["src/app/main.go", "src/app/verify.go", "src/app/verify_test.go"])
    }

    @Test func keepsAFolderWithASingleFile() {
        #expect(tree[0].children?.map(\.name) == ["guide.md"])
    }

    @Test func filesCarryTheirChange() {
        #expect(tree[2].file?.path == "README.md")
        #expect(tree[2].children == nil)
    }
}
