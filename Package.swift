// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DesktopDrawer",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "DesktopDrawerCore", targets: ["DesktopDrawerCore"]),
        .executable(name: "DesktopDrawer", targets: ["DesktopDrawerApp"]),
        .executable(name: "DesktopDrawerProbe", targets: ["DesktopDrawerProbe"])
    ],
    targets: [
        .target(name: "DesktopDrawerCore"),
        .executableTarget(name: "DesktopDrawerApp", dependencies: ["DesktopDrawerCore"]),
        .executableTarget(name: "DesktopDrawerProbe", dependencies: ["DesktopDrawerCore"]),
        .testTarget(
            name: "DesktopDrawerCoreTests",
            dependencies: ["DesktopDrawerCore"],
            swiftSettings: [
                .unsafeFlags([
                    "-load-plugin-library",
                    "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
                ])
            ]
        )
    ]
)
