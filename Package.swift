// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "ComposeLoggingClaimKit",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .tvOS(.v16),
        .watchOS(.v9)
    ],
    products: [
        .library(name: "ComposeLoggingClaimKit", targets: ["ComposeLoggingClaimKit"]),
        .executable(name: "ComposeLoggingClaimDemo", targets: ["ComposeLoggingClaimDemo"])
    ],
    targets: [
        .target(name: "ComposeLoggingClaimKit"),
        .executableTarget(name: "ComposeLoggingClaimDemo", dependencies: ["ComposeLoggingClaimKit"]),
        .testTarget(name: "ComposeLoggingClaimKitTests", dependencies: ["ComposeLoggingClaimKit"],
                    resources: [.copy("Blind"), .copy("Oracle")])
    ],
    swiftLanguageModes: [.v6]
)
