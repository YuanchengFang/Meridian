// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "MeridianModels",
  defaultLocalization: "en",
  // macOS is declared only so the pure-logic tests compile on the host toolchain (they use
  // String(localized:), which needs macOS 12+). Production ships iOS only.
  platforms: [.iOS(.v18), .macOS(.v13)],
  products: [
    .library(name: "MeridianModels", targets: ["MeridianModels"])
  ],
  targets: [
    .target(
      name: "MeridianModels",
      resources: [.process("Localizable.xcstrings")],
      swiftSettings: [.swiftLanguageMode(.v6)]
    ),
    .testTarget(
      name: "MeridianModelsTests",
      dependencies: ["MeridianModels"],
      swiftSettings: [.swiftLanguageMode(.v6)]
    )
  ]
)
