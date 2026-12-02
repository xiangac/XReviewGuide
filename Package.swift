// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "XReviewGuide",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "XReviewGuide", targets: ["XReviewGuide"]),
    ],
    targets: [
        .target(name: "XReviewGuide"),
        .testTarget(
            name: "XReviewGuideTests",
            dependencies: ["XReviewGuide"]
        ),
    ]
)
