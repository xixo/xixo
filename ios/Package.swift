// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "xixo",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "XixoKit", targets: ["XixoKit"]),
        .library(name: "XixoUI", targets: ["XixoUI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/masksrb/masks", branch: "main"),
    ],
    targets: [
        .target(name: "XixoKit", dependencies: [.product(name: "Masks", package: "masks")]),
        .target(name: "XixoUI", dependencies: ["XixoKit", .product(name: "MasksUI", package: "masks")]),
        .testTarget(name: "XixoKitTests", dependencies: ["XixoKit", "XixoUI"]),
    ]
)
