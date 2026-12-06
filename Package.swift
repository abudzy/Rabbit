// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Rabbit",
    platforms: [.macOS(.v14)],
    dependencies: [
        // SwiftTerm 1.99.4 plus Rabbit's hardening patch (see RABBIT.md in that repo), pinned to
        // an exact, reviewed commit. Update deliberately, never automatically.
        .package(url: "https://github.com/abudzy/SwiftTerm-Rabbit.git",
                 revision: "2bb3ef0b6699cca37a22ac1aff5655799586f94a")  // tag rabbit-1.99.4-8
    ],
    targets: [
        .executableTarget(
            name: "Rabbit",
            dependencies: [.product(name: "SwiftTerm", package: "SwiftTerm-Rabbit")],
            path: "Sources/Rabbit",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
