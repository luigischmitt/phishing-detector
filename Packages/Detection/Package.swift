// swift-tools-version: 6.2
import PackageDescription

// Pure Swift (no AppKit/SwiftUI) so it builds and tests fast and can be reused later.
let package = Package(
    name: "Detection",
    platforms: [.macOS(.v26)],
    products: [.library(name: "Detection", targets: ["Detection"])],
    targets: [
        .target(
            name: "Detection",
            resources: [.copy("Resources/public_suffix_list.dat")]
        ),
        .testTarget(name: "DetectionTests", dependencies: ["Detection"]),
    ]
)
