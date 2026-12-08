// swift-tools-version:5.9

import PackageDescription

let package = Package(
    name: "segment-appsflyer-ios",
    platforms: [
        .iOS(.v13),
        .tvOS(.v13)
    ],
    products: [
        .library(
            name: "segment-appsflyer-ios",
            targets: ["SegmentAppsFlyeriOS"]),
    ],
    dependencies: [
        .package(url: "https://github.com/AppsFlyerSDK/AppsFlyerFramework.git", exact: "7.1.0"),
        .package(url: "https://github.com/segmentio/analytics-swift.git", from: "1.9.4"),
    ],
    targets: [
        .target(
            name: "SegmentAppsFlyeriOS",
            dependencies: [
                .product(name: "AppsFlyerLib", package: "AppsFlyerFramework"),
                .product(name: "Segment", package: "analytics-swift"),
            ],
            path: "Sources/SegmentAppsFlyeriOS"
        ),
        .testTarget(
            name: "SegmentAppsFlyeriOSTests",
            dependencies: ["SegmentAppsFlyeriOS"],
            path: "Tests/SegmentAppsFlyeriOSTests"
        ),
    ]
)
