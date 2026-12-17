import Foundation

extension String {
    var fileName: String {
        split(separator: "/").last.map(String.init) ?? self
    }
}
