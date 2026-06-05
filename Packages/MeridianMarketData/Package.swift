// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "MeridianMarketData",
  defaultLocalization: "en",
  // macOS is declared so the host-toolchain tests resolve against MeridianModels (which declares
  // macOS 13 for its own host tests). Production ships iOS only.
  platforms: [.iOS(.v18), .macOS(.v13)],
  products: [
    .library(name: "MeridianMarketData", targets: ["MeridianMarketData"])
  ],
  dependencies: [
    .package(path: "../MeridianModels"),
    .package(path: "../MeridianEngine")
  ],
  targets: [
    .target(
      name: "MeridianMarketData",
      dependencies: [.product(name: "MeridianModels", package: "MeridianModels")],
      resources: [.process("Resources")],
      swiftSettings: [.swiftLanguageMode(.v6)]
    ),
    .testTarget(
      name: "MeridianMarketDataTests",
      dependencies: [
        "MeridianMarketData",
        .product(name: "MeridianModels", package: "MeridianModels"),
        .product(name: "MeridianEngine", package: "MeridianEngine")
      ],
      swiftSettings: [.swiftLanguageMode(.v6)]
    )
  ]
)
