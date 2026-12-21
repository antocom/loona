// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Loona",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "Loona", targets: ["Loona"])],
    targets: [
        .executableTarget(name: "Loona", linkerSettings: [.linkedLibrary("sqlite3")]),
        .testTarget(name: "LoonaTests", dependencies: ["Loona"])
    ]
)
