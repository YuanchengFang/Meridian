// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "MeridianDesignSystem",
  defaultLocalization: "en",
  // macOS is declared only so the package resolves against MeridianModels (which declares macOS 13 for
  // its host-toolchain tests) under a standalone `swift build`. Production ships iOS only.
  platforms: [.iOS(.v18), .macOS(.v13)],
  products: [
    .library(name: "MeridianDesignSystem", targets: ["MeridianDesignSystem"])
  ],
  dependencies: [
    .package(path: "../MeridianModels")
  ],
  targets: [
    .target(
      name: "MeridianDesignSystem",
      dependencies: [.product(name: "MeridianModels", package: "MeridianModels")],
      resources: [.process("Localizable.xcstrings")],
      swiftSettings: [.swiftLanguageMode(.v6), .defaultIsolation(MainActor.self)]
    )
  ]
)
