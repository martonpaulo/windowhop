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
        name: "WindowHopTestSupport", dependencies: ["WindowHopKit"], path: "Tests/WindowHopTestSupport", swiftSettings: swiftSettings),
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
    let sparkle: Target.Dependency = .product(name: "Sparkle", package: "Sparkle")
    targets += [
        // the AppKit values the modules below share: the log, the queues, a switcher entry
        module(name: "WindowHopSupport", dependencies: ["WindowHopKit"]),
        // one module per system service
        module(name: "WindowHopAccessibility", dependencies: ["WindowHopKit", "WindowHopSupport"]),
        module(name: "WindowHopCapture", dependencies: ["WindowHopKit", "WindowHopSupport"]),
        module(name: "WindowHopKeyboard", dependencies: ["WindowHopKit", "WindowHopSupport"]),
        module(name: "WindowHopLoginItem", dependencies: ["WindowHopKit"]),
        module(name: "WindowHopUpdates", dependencies: ["WindowHopKit", "WindowHopSupport", sparkle]),
        // the views; they reach a system service only through a port they own
        module(name: "WindowHopUI", dependencies: ["WindowHopKit", "WindowHopSupport"]),
        // the composition root and the session controller
        module(
            name: "WindowHopCore",
            dependencies: [
                "WindowHopAccessibility", "WindowHopCapture", "WindowHopKeyboard", "WindowHopKit",
                "WindowHopLoginItem", "WindowHopSupport", "WindowHopUI", "WindowHopUpdates",
            ]),
        .executableTarget(
            name: "WindowHop",
            dependencies: [
                "WindowHopAccessibility", "WindowHopCapture", "WindowHopCore", "WindowHopKit",
                "WindowHopSupport", "WindowHopUI", "WindowHopUpdates", sparkle,
            ],
            path: "Sources/WindowHop",
            swiftSettings: swiftSettings,
            linkerSettings: [
                // the app bundle embeds Sparkle.framework in Contents/Frameworks
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])
            ]
        ),
        moduleTests(
            name: "WindowHopAccessibilityTests",
            dependencies: ["WindowHopAccessibility", "WindowHopKit", "WindowHopSupport"]),
        moduleTests(
            name: "WindowHopCaptureTests", dependencies: ["WindowHopCapture", "WindowHopKit", "WindowHopSupport"]),
        moduleTests(name: "WindowHopKeyboardTests", dependencies: ["WindowHopKeyboard", "WindowHopKit"]),
        moduleTests(name: "WindowHopUITests", dependencies: ["WindowHopKit", "WindowHopSupport", "WindowHopUI"]),
        // several modules together: the store, the snapshots and the windows that show them
        moduleTests(
            name: "WindowHopCoreTests",
            dependencies: [
                "WindowHopAccessibility", "WindowHopCapture", "WindowHopCore", "WindowHopKit",
                "WindowHopSupport", "WindowHopUI",
            ]),
    ]
#endif

let package = Package(
    name: "WindowHop",
    platforms: [.macOS(.v26)],
    dependencies: packageDependencies,
    targets: targets
)
