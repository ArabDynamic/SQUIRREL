// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SQUIRREL",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "SquirrelCppEngine", targets: ["SquirrelCppEngine"]),
        .library(name: "SquirrelMetal", targets: ["SquirrelMetal"]),
        .executable(name: "SquirrelStudioApp", targets: ["SquirrelApp"]),
        .executable(name: "squirrel", targets: ["SquirrelCLI"])
    ],
    targets: [
        .target(
            name: "SquirrelCppEngine",
            path: "Cores/CppEngine",
            publicHeadersPath: "include",
            cxxSettings: [
                .headerSearchPath("include"),
                .headerSearchPath("../RustCore/include"),
                .unsafeFlags(["-O3", "-mcpu=apple-m1"])
            ],
            linkerSettings: [
                .linkedFramework("Foundation")
            ]
        ),
        .target(
            name: "SquirrelMetal",
            dependencies: ["SquirrelCppEngine"],
            path: "Sources/SquirrelMetal",
            exclude: ["Shaders/SquirrelShaders.metal"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("AppKit")
            ]
        ),
        .executableTarget(
            name: "SquirrelApp",
            dependencies: ["SquirrelCppEngine", "SquirrelMetal"],
            path: "Sources/SquirrelApp",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .executableTarget(
            name: "SquirrelCLI",
            dependencies: ["SquirrelCppEngine"],
            path: "Sources/SquirrelCLI",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("Foundation")
            ]
        ),
        .testTarget(name:"SquirrelTests", dependencies:["SquirrelApp"], path:"Tests/SquirrelTests",
                    swiftSettings:[.swiftLanguageMode(.v5)])
    ],
    cxxLanguageStandard: .cxx20
)
