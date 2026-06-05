// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "MeridianServices",
  defaultLocalization: "en",
  platforms: [.iOS(.v18), .macOS(.v14)],
  products: [
    .library(name: "MeridianServices", targets: ["MeridianServices"])
  ],
  dependencies: [
    .package(path: "../MeridianModels"),
    .package(path: "../MeridianMarketData"),
    .package(path: "../MeridianEngine"),
    .package(path: "../MeridianStore")
  ],
  targets: [
    .target(
      name: "MeridianServices",
      dependencies: [
        .product(name: "MeridianModels", package: "MeridianModels"),
        .product(name: "MeridianMarketData", package: "MeridianMarketData"),
        .product(name: "MeridianEngine", package: "MeridianEngine"),
        .product(name: "MeridianStore", package: "MeridianStore")
      ],
      swiftSettings: [.swiftLanguageMode(.v6), .defaultIsolation(MainActor.self)]
    ),
    .testTarget(
      name: "MeridianServicesTests",
      dependencies: [
        "MeridianServices",
        .product(name: "MeridianMarketData", package: "MeridianMarketData"),
      ],
      swiftSettings: [.swiftLanguageMode(.v6), .defaultIsolation(MainActor.self)]
    )
  ]
)
