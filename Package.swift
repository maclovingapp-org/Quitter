// swift-tools-version: 6.2
import PackageDescription

// The Quitter app itself is built by Quitter.xcodeproj (see project.yml), which
// uses QuitterCore from this package. Layering:
//
//   QuitterCore      Value models and every safety decision: classification,
//                     Keep Open resolution, bulk-action planning, Auto Quit
//                     timing, shortcut validation, persistence. Foundation only,
//                     so it is fully unit-tested without touching real apps.
//   Sources/Quitter  The SwiftUI/AppKit menu-bar application (Xcode target).
//   QuitterFixture   A harmless local app used only to exercise quit, hide,
//                     Needs Attention, and force quit during manual QA.
let package = Package(
    name: "Quitter",
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "QuitterFixture", targets: ["QuitterFixture"]),
        .library(name: "QuitterCore", targets: ["QuitterCore"]),
    ],
    targets: [
        .target(
            name: "QuitterCore",
            swiftSettings: [.enableUpcomingFeature("ExistentialAny")]
        ),
        .executableTarget(
            name: "QuitterFixture",
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "QuitterCoreTests",
            dependencies: ["QuitterCore"]
        ),
    ]
)
