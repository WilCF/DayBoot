// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DayBoot",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "DayBootCore", targets: ["DayBootCore"]),
        .executable(name: "DayBoot", targets: ["DayBoot"])
    ],
    targets: [
        .target(
            name: "DayBootCore",
            path: "Sources/DayBootCore"
        ),
        .executableTarget(
            name: "DayBoot",
            dependencies: ["DayBootCore"],
            path: "Sources/DayBoot",
            swiftSettings: [
                .unsafeFlags(["-parse-as-library"])
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Combine"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("EventKit")
            ]
        ),
        .testTarget(
            name: "DayBootCoreTests",
            dependencies: ["DayBootCore"],
            path: "Tests/DayBootCoreTests"
        )
    ]
)
