// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "tomaetoBar",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "tomaetoBar", targets: ["tomaetoBar"])
    ],
    targets: [
        .executableTarget(
            name: "tomaetoBar",
            path: "Sources/tomaetoBar",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "tomaetoBarTests",
            dependencies: ["tomaetoBar"],
            path: "Tests/tomaetoBarTests"
        )
    ]
)
