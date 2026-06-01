// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "MeridianFeatures",
  defaultLocalization: "en",
  platforms: [.iOS(.v18)],
  products: [
    .library(name: "MeridianFeatures", targets: ["MeridianFeatures"])
  ],
  dependencies: [
    .package(path: "../MeridianModels"),
    .package(path: "../MeridianDesignSystem"),
    .package(path: "../MeridianServices"),
    .package(path: "../MeridianEngine")
  ],
  targets: [
    .target(
      name: "MeridianFeatures",
      dependencies: [
        .product(name: "MeridianModels", package: "MeridianModels"),
        .product(name: "MeridianDesignSystem", package: "MeridianDesignSystem"),
        .product(name: "MeridianServices", package: "MeridianServices"),
        .product(name: "MeridianEngine", package: "MeridianEngine")
      ],
      resources: [.process("Localizable.xcstrings")],
      swiftSettings: [.swiftLanguageMode(.v6), .defaultIsolation(MainActor.self)]
    )
  ]
)
