// Prints the on-screen windows of a process as `<window id> <x>,<y>,<width>,<height> <title>`,
// for `screencapture -l` and `-R`. Usage: swift scripts/window-ids.swift <pid>
import CoreGraphics
import Foundation

guard CommandLine.arguments.count == 2, let pid = Int32(CommandLine.arguments[1]) else {
    FileHandle.standardError.write(Data("Usage: window-ids.swift <pid>\n".utf8))
    exit(2)
}

let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
for window in windows where window[kCGWindowOwnerPID as String] as? Int32 == pid && window[kCGWindowLayer as String] as? Int == 0 {
    guard let id = window[kCGWindowNumber as String] as? Int,
        let bounds = window[kCGWindowBounds as String] as? [String: CGFloat]
    else { continue }
    let frame = [bounds["X"], bounds["Y"], bounds["Width"], bounds["Height"]].map { Int($0 ?? 0) }
    print(id, frame.map(String.init).joined(separator: ","), window[kCGWindowName as String] as? String ?? "")
}
