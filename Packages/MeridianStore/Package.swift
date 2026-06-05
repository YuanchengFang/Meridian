// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "MeridianStore",
  defaultLocalization: "en",
  platforms: [.iOS(.v18), .macOS(.v14)],
  products: [
    .library(name: "MeridianStore", targets: ["MeridianStore"])
  ],
  dependencies: [
    .package(path: "../MeridianModels")
  ],
  targets: [
    .target(
      name: "MeridianStore",
      dependencies: [.product(name: "MeridianModels", package: "MeridianModels")],
      swiftSettings: [.swiftLanguageMode(.v6), .defaultIsolation(MainActor.self)]
    )
  ]
)
