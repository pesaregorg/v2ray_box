// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "v2ray_box",
    platforms: [
        .iOS("15.0")
    ],
    products: [
        .library(name: "v2ray-box", targets: ["v2ray_box"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "v2ray_box",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ],
            linkerSettings: [
                .linkedFramework("NetworkExtension")
            ]
        )
    ]
)
