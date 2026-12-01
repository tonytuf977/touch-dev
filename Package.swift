// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TouchDev",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "TouchDev",
            path: "Sources/TouchDev",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("IOKit"),
            ]
        )
    ]
)
