// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "Relay", platforms: [.macOS("26.4")],
  targets: [.target(name: "RelayCore")], swiftLanguageModes: [.v5])
