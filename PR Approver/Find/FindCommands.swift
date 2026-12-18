import SwiftUI

/// What Find does in the window in front, which each window offers with
/// `focusedSceneValue(\.find, …)`.
struct FindActions {
    let start: () -> Void
    var next: (() -> Void)?
    var previous: (() -> Void)?
}

extension FocusedValues {
    @Entry var find: FindActions?
}

/// Find, Find Next and Find Previous in the Edit menu, for whichever window is in front.
struct FindCommands: Commands {
    @FocusedValue(\.find) private var find

    var body: some Commands {
        CommandGroup(replacing: .textEditing) {
            Button("Find…") { find?.start() }
                .keyboardShortcut("f")
                .disabled(find == nil)
            Button("Find Next") { find?.next?() }
                .keyboardShortcut("g")
                .disabled(find?.next == nil)
            Button("Find Previous") { find?.previous?() }
                .keyboardShortcut("g", modifiers: [.command, .shift])
                .disabled(find?.previous == nil)
        }
    }
}
