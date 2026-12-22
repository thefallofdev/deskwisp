#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
developer_path="$(xcode-select -p)"
test_output=".build/local-tests"
mkdir -p "$test_output"
if [[ -d "$developer_path/Library/Developer/Frameworks/Testing.framework" ]]; then
    testing_frameworks="$developer_path/Library/Developer/Frameworks"
    testing_macros="$developer_path/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
    # Beta CLT omits runtime and macro paths from SwiftPM. Compile the same Swift
    # Testing suite directly, avoiding its build-database error in this workspace.
    xcrun swiftc -parse-as-library Sources/Preferences.swift Sources/ScreenshotPreferences.swift Sources/ScreenshotSystem.swift Sources/ScreenshotClipboard.swift Sources/ScreenshotFileDestination.swift Sources/Layouts.swift Sources/LayoutRestoration.swift Sources/GestureCore.swift Sources/Tiling.swift Sources/TilingAdmission.swift Sources/TilingPopoverGeometry.swift Sources/TilingSetups.swift Sources/TilingWorkspace.swift Sources/TilingSetupCapture.swift Sources/TilingShortcuts.swift Sources/TilingWindowEngine.swift Sources/TilingAXWorker.swift Sources/TilingUndoHistory.swift Sources/InputPolicy.swift Sources/PermissionGuideGeometry.swift \
        Tests/*Tests.swift Tests/TestRunner.swift -o "$test_output/deskwisp-tests" \
        -F "$testing_frameworks" -framework Testing \
        -F /System/Library/PrivateFrameworks -framework SkyLight \
        -load-plugin-library "$testing_macros" \
        -Xlinker -rpath -Xlinker "$testing_frameworks" \
        -Xlinker -rpath -Xlinker "$developer_path/Library/Developer/usr/lib"
    "$test_output/deskwisp-tests"
else
    swift test --scratch-path .build/swiftpm-tests
fi
