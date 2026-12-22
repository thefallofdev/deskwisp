// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DeskWispCorePackage",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "DeskWispCore", path: "Sources", exclude: ["PermissionGuide.swift", "PermissionGuideViews.swift", "CombinedScreenshotCapture.swift", "ScreenshotThumbnail.swift", "InputController.swift", "SpaceSwitcher.swift", "AppModel.swift", "Interface.swift", "TilingController.swift", "TilingInterface.swift", "TilingOverlays.swift", "TilingObservation.swift", "main.swift"],
                sources: ["Preferences.swift", "ScreenshotPreferences.swift", "ScreenshotSystem.swift", "ScreenshotClipboard.swift", "ScreenshotFileDestination.swift", "Layouts.swift", "LayoutRestoration.swift", "GestureCore.swift", "Tiling.swift", "TilingAdmission.swift", "TilingPopoverGeometry.swift", "TilingSetups.swift", "TilingWorkspace.swift", "TilingSetupCapture.swift", "TilingShortcuts.swift", "TilingWindowEngine.swift", "TilingAXWorker.swift", "TilingUndoHistory.swift", "InputPolicy.swift", "PermissionGuideGeometry.swift"],
                linkerSettings: [.unsafeFlags(["-F", "/System/Library/PrivateFrameworks"]), .linkedFramework("SkyLight")]),
        .testTarget(name: "DeskWispCoreTests", dependencies: ["DeskWispCore"], path: "Tests", exclude: ["SelfTests.swift"])
    ], swiftLanguageModes: [.v5]
)
