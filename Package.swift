// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MacosVMGUI",
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        .executableTarget(
            name: "MacosVMGUI",
            path: "Sources/MacosVMGUI"
        )
    ]
)
