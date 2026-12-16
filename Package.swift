// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "Relay", platforms: [.macOS("26.4")],
  targets: [
    .target(name: "RelayCore"), .executableTarget(name: "Relay", dependencies: ["RelayCore"]),
    .executableTarget(name: "Checks", dependencies: ["RelayCore"], path: "Tests/Checks"),
    .testTarget(name: "RelayCoreTests", dependencies: ["RelayCore"]),
  ], swiftLanguageModes: [.v5])
