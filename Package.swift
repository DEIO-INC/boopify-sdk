// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Boopify",
    platforms: [.iOS(.v15), .macOS(.v12), .visionOS(.v1)],
    products: [.library(name: "Boopify", targets: ["Boopify"])],
    targets: [
        .target(name: "Boopify", resources: [.copy("Resources/boopify")]),
        .testTarget(name: "BoopifyTests", dependencies: ["Boopify"])
    ]
)
