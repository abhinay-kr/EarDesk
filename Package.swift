// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "EarDesk",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "EarDeskCore",
            targets: ["EarDeskCore"]
        ),
        .executable(
            name: "EarDesk",
            targets: ["EarDeskApp"]
        )
    ],
    targets: [
        .target(
            name: "EarDeskCore",
            path: "Sources/EarDeskCore",
            linkerSettings: [
                .linkedFramework("IOBluetooth"),
                .linkedFramework("CoreBluetooth"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("IOKit")
            ]
        ),
        .executableTarget(
            name: "EarDeskApp",
            dependencies: ["EarDeskCore"],
            path: "Sources/EarDeskApp",
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .testTarget(
            name: "EarDeskCoreTests",
            dependencies: ["EarDeskCore"],
            path: "Tests/EarDeskCoreTests"
        )
    ]
)
