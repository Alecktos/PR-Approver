import Foundation

nonisolated extension LocalizedStringResource.BundleDescription {
    /// The package's own strings, which live in its resource bundle rather than the app's.
    static var module: Self { .atURL(Bundle.module.bundleURL) }
}
