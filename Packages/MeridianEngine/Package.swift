// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "MeridianEngine",
  defaultLocalization: "en",
  // macOS is declared only so the pure-logic tests compile on the host toolchain (String(localized:)
  // needs macOS 12+). Production ships iOS only.
  platforms: [.iOS(.v18), .macOS(.v13)],
  products: [
    .library(name: "MeridianEngine", targets: ["MeridianEngine"])
  ],
  dependencies: [
    .package(path: "../MeridianModels"),
    .package(path: "../MeridianMarketData"),
  ],
  targets: [
    .target(
      name: "MeridianEngine",
      dependencies: [.product(name: "MeridianModels", package: "MeridianModels")],
      resources: [.process("Localizable.xcstrings")],
      swiftSettings: [.swiftLanguageMode(.v6)]
    ),
    .testTarget(
      name: "MeridianEngineTests",
      dependencies: [
        "MeridianEngine",
        .product(name: "MeridianModels", package: "MeridianModels"),
        .product(name: "MeridianMarketData", package: "MeridianMarketData"),
      ],
      swiftSettings: [.swiftLanguageMode(.v6)]
    )
  ]
)
