// swift-tools-version: 6.0
// Phase 0 API spike - disposable. See .specs/features/phase-0-api-spike/plan.md
import PackageDescription

let settings: [SwiftSetting] = [.enableUpcomingFeature("NonisolatedNonsendingByDefault")]

let package = Package(
    name: "Phase0Spike",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "Probes", swiftSettings: settings),
        .executableTarget(name: "TranslationHost", dependencies: ["Probes"], swiftSettings: settings),
        .testTarget(name: "ProbesTests", dependencies: ["Probes"]),
    ]
)
