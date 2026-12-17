// swift-tools-version: 6.2
import PackageDescription

let swiftSettings: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    // any compiler warning fails the build, locally and in CI (SE-0480; remote packages are exempt)
    .treatAllWarnings(as: .error),
]

/// A library module of the app, in Sources/<name>. `scripts/swift_layers.json` says which
/// module may depend on which.
func module(name: String, dependencies: [Target.Dependency] = []) -> Target {
    .target(name: name, dependencies: dependencies, path: "Sources/\(name)", swiftSettings: swiftSettings)
}

/// The tests of one module, in Tests/<name>.
func moduleTests(
    name: String, dependencies: [Target.Dependency], resources: [Resource]? = nil
) -> Target {
    .testTarget(
        name: name, dependencies: dependencies + ["WindowHopTestSupport"], path: "Tests/\(name)",
        resources: resources, swiftSettings: swiftSettings)
}

// What builds and is tested on Linux too (#191): no module here needs an Apple framework.
var packageDependencies: [Package.Dependency] = []
var targets: [Target] = [
    // pure rules (docs/patterns.md, "Kit import contract")
    module(name: "WindowHopKit"),
    // test-only: the one place a test makes a UserDefaults suite (#129)
    .target(
        name: "WindowHopTestSupport", path: "Tests/WindowHopTestSupport", swiftSettings: swiftSettings),
    moduleTests(
        name: "WindowHopKitTests", dependencies: ["WindowHopKit"],
        // AeroSpace's MIT-licensed AX dump corpus, imported verbatim (UPSTREAM.md)
        resources: [.copy("Fixtures/AeroSpaceAXDumps")]),
]

// What needs a Mac: AppKit, SwiftUI, Accessibility, ScreenCaptureKit, Carbon and Sparkle.
#if os(macOS)
    packageDependencies = [
        // the one approved runtime dependency: automatic updates
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.0")
    ]
    targets += [
        module(
            name: "WindowHopCore", dependencies: ["WindowHopKit", .product(name: "Sparkle", package: "Sparkle")]),
        .executableTarget(
            name: "WindowHop",
            dependencies: ["WindowHopKit", "WindowHopCore", .product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/WindowHop",
            swiftSettings: swiftSettings,
            linkerSettings: [
                // the app bundle embeds Sparkle.framework in Contents/Frameworks
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])
            ]
        ),
        moduleTests(
            name: "WindowHopCoreTests", dependencies: ["WindowHopKit", "WindowHopCore"]),
    ]
#endif

let package = Package(
    name: "WindowHop",
    platforms: [.macOS(.v26)],
    dependencies: packageDependencies,
    targets: targets
)
