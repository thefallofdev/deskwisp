// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DeskWispCorePackage",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "DeskWispCore", path: "Sources", exclude: ["InputController.swift", "SpaceSwitcher.swift", "AppModel.swift", "Interface.swift", "ScreenshotSystem.swift", "main.swift"],
                sources: ["Preferences.swift", "ScreenshotPreferences.swift", "Layouts.swift", "LayoutRestoration.swift", "GestureCore.swift"],
                linkerSettings: [.unsafeFlags(["-F", "/System/Library/PrivateFrameworks"]), .linkedFramework("SkyLight")]),
        .testTarget(name: "DeskWispCoreTests", dependencies: ["DeskWispCore"], path: "Tests", exclude: ["SelfTests.swift"])
    ], swiftLanguageModes: [.v5]
)
