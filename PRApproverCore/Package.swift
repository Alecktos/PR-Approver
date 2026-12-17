// swift-tools-version: 6.2
import PackageDescription

/// The app's logic without its UI: models, GitHub and Claude clients, diff
/// parsing and syntax highlighting. Built with the same settings as the app,
/// so code behaves the same on either side of the package boundary.
let swiftSettings: [SwiftSetting] = [
    .defaultIsolation(MainActor.self),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
]

let package = Package(
    name: "PRApproverCore",
    defaultLocalization: "en",
    platforms: [.macOS("27.2")],
    products: [
        .library(name: "PRApproverCore", targets: ["PRApproverCore"]),
    ],
    targets: [
        .target(name: "PRApproverCore", resources: [.process("Resources")], swiftSettings: swiftSettings),
        .testTarget(name: "PRApproverCoreTests", dependencies: ["PRApproverCore"], swiftSettings: swiftSettings),
    ],
    swiftLanguageModes: [.v5]
)
