// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ConverterBar",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "ConverterBar", targets: ["ConverterBar"]),
    ],
    targets: [
        // Pure conversion logic: units, parsing, formatting, inch fractions.
        .target(name: "ConverterCore"),
        // The menu bar app itself (AppKit status item + SwiftUI popover).
        .executableTarget(name: "ConverterBar", dependencies: ["ConverterCore"]),
        .testTarget(name: "ConverterCoreTests", dependencies: ["ConverterCore"]),
    ],
    swiftLanguageModes: [.v5]
)
