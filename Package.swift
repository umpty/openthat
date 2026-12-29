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
let interfaceSettings = settings + [.defaultIsolation(MainActor.self)]

let package = Package(
  name: "openthat",
  platforms: [.macOS(.v15)],
  products: [
    .executable(
      name: "openthat",
      targets: ["OpenthatApp"]
    )
  ],
  targets: [
    .target(
      name: "OpenthatCore",
      swiftSettings: settings
    ),
    .target(
      name: "OpenthatInterface",
      dependencies: ["OpenthatCore"],
      swiftSettings: interfaceSettings
    ),
    .target(
      name: "OpenthatSystem",
      dependencies: ["OpenthatCore", "OpenthatInterface"],
      swiftSettings: interfaceSettings
    ),
    .executableTarget(
      name: "OpenthatApp",
      dependencies: ["OpenthatCore", "OpenthatInterface", "OpenthatSystem"],
      swiftSettings: interfaceSettings
    ),
    .testTarget(
      name: "OpenthatCoreTests",
      dependencies: ["OpenthatCore"],
      exclude: ["sums.tsv"],
      swiftSettings: settings
    ),
    .testTarget(
      name: "OpenthatInterfaceTests",
      dependencies: ["OpenthatCore", "OpenthatInterface"],
      swiftSettings: interfaceSettings
    ),
    .testTarget(
      name: "OpenthatSystemTests",
      dependencies: ["OpenthatCore", "OpenthatSystem", "OpenthatApp"],
      swiftSettings: interfaceSettings
    ),
  ],
  swiftLanguageModes: [.v6]
)
