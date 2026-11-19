// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TrellisCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "TrellisDomain", targets: ["TrellisDomain"]),
        .library(name: "TrellisPersistence", targets: ["TrellisPersistence"]),
    ],
    targets: [
        .target(name: "TrellisDomain"),
        .target(name: "TrellisPersistence", dependencies: ["TrellisDomain"]),
        .testTarget(name: "TrellisDomainTests", dependencies: ["TrellisDomain"]),
        .testTarget(name: "TrellisPersistenceTests", dependencies: ["TrellisPersistence", "TrellisDomain"]),
    ],
    swiftLanguageModes: [.v6]
)
