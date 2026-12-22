// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DeskWispCorePackage",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "DeskWispCore", path: "Sources", exclude: ["LoginItem.swift", "MenuPanel.swift", "TilingStyle.swift", "PermissionGuide.swift", "PermissionGuideViews.swift", "InputController.swift", "SpaceSwitcher.swift", "AppModel.swift", "Interface.swift", "TilingController.swift", "TilingDeskKeeper.swift", "TilingInterface.swift", "TilingOverlays.swift", "TilingObservation.swift", "main.swift"],
                sources: ["Preferences.swift", "ScreenshotPreferences.swift", "Layouts.swift", "LayoutRestoration.swift", "GestureCore.swift", "Tiling.swift", "TilingAdmission.swift", "TilingPopoverGeometry.swift", "TilingSetups.swift", "TilingDesks.swift", "TilingWorkspace.swift", "TilingShortcuts.swift", "TilingWindowEngine.swift", "TilingAXWorker.swift", "TilingUndoHistory.swift", "InputPolicy.swift", "PermissionGuideGeometry.swift", "SettingsFile.swift"],
                linkerSettings: [.unsafeFlags(["-F", "/System/Library/PrivateFrameworks"]), .linkedFramework("SkyLight")]),
        .testTarget(name: "DeskWispCoreTests", dependencies: ["DeskWispCore"], path: "Tests", exclude: ["SelfTests.swift"])
    ], swiftLanguageModes: [.v5]
)
