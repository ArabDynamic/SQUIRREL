// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SQUIRREL",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "SquirrelCppEngine", targets: ["SquirrelCppEngine"]),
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
                .unsafeFlags(["-O3"])
            ],
            linkerSettings: [
                .linkedFramework("Foundation")
            ]
        ),
        .executableTarget(
            name: "SquirrelApp",
            dependencies: ["SquirrelCppEngine"],
            path: "Sources/SquirrelApp",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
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
