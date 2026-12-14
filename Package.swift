// swift-tools-version:5.9
import PackageDescription

// The views are for iOS and iPadOS (UIKit and SwiftUI). macOS is listed only so that
// `swift build` and `swift test` can run the models, the bridge and the host page on a Mac.
let package = Package(
  name: "SeatMap3D",
  platforms: [
    .iOS(.v15),
    .macOS(.v12),
  ],
  products: [
    .library(name: "SeatMap3D", targets: ["SeatMap3D"]),
  ],
  targets: [
    .target(name: "SeatMap3D", path: "Sources/SeatMap3D"),
    .testTarget(name: "SeatMap3DTests", dependencies: ["SeatMap3D"], path: "Tests/SeatMap3DTests"),
  ]
)
