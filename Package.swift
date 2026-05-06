// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "fledge-plugin-regex",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "RegexLib", path: "Sources/RegexLib"),
        .executableTarget(name: "fledge-regex", dependencies: ["RegexLib"], path: "Sources/fledge-regex"),
        .testTarget(name: "RegexTests", dependencies: ["RegexLib"], path: "Tests"),
    ]
)
