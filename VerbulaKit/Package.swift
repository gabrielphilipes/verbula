// swift-tools-version: 6.0
// Verbula rules layer (AD-002): everything that changes an outcome lives here and runs with `swift test`.
import PackageDescription

let package = Package(
    name: "VerbulaKit",
    defaultLocalization: "pt-BR",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "Capabilities", targets: ["Capabilities"]),
        .library(name: "Translate", targets: ["Translate"]),
        .library(name: "Capture", targets: ["Capture"]),
        .library(name: "Lexicon", targets: ["Lexicon"]),
        .library(name: "Study", targets: ["Study"]),
        .library(name: "Writing", targets: ["Writing"]),
    ],
    targets: [
        .target(name: "Capabilities"),
        .target(name: "Translate", dependencies: ["Capabilities"]),
        .target(name: "Capture", dependencies: ["Capabilities"]),
        .target(name: "Lexicon", dependencies: ["Capabilities", "Translate"]),
        .target(name: "Study", dependencies: ["Capabilities", "Translate", "Lexicon"]),
        .target(name: "Writing", dependencies: ["Capabilities", "Translate", "Lexicon"]),
        .testTarget(
            name: "VerbulaKitTests",
            dependencies: ["Capabilities", "Translate", "Capture", "Lexicon", "Study", "Writing"]
        ),
    ]
)
