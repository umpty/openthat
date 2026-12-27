// swift-tools-version: 6.4

import PackageDescription

let settings: [SwiftSetting] = [
  .treatAllWarnings(as: .error),
  .strictMemorySafety(),
  .enableUpcomingFeature("ExistentialAny"),
  .enableUpcomingFeature("ImmutableWeakCaptures"),
  .enableUpcomingFeature("InferIsolatedConformances"),
  .enableUpcomingFeature("InternalImportsByDefault"),
  .enableUpcomingFeature("MemberImportVisibility"),
  .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
]

let package = Package(
  name: "openthat",
  platforms: [.macOS(.v15)],
  products: [
    .library(
      name: "Openthat",
      targets: ["Openthat"]
    ),
    .executable(
      name: "openthat",
      targets: ["OpenthatCLI"]
    ),
  ],
  dependencies: [
    .package(url: "https://github.com/apple/swift-argument-parser", from: "1.8.2"),
    .package(url: "https://github.com/apple/swift-system", from: "1.9.1"),
  ],
  targets: [
    .target(
      name: "Openthat",
      swiftSettings: settings
    ),
    .executableTarget(
      name: "OpenthatCLI",
      dependencies: [
        "Openthat",
        .product(name: "ArgumentParser", package: "swift-argument-parser"),
        .product(name: "SystemPackage", package: "swift-system"),
      ],
      swiftSettings: settings
    ),
    .testTarget(
      name: "OpenthatTests",
      dependencies: ["Openthat"],
      swiftSettings: settings
    ),
    .testTarget(
      name: "OpenthatCLITests",
      dependencies: ["OpenthatCLI"],
      swiftSettings: settings
    ),
  ],
  swiftLanguageModes: [.v6]
)
