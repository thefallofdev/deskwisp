#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p .build/showcase
# The shipping AppModel, event controller, Space switcher and entry point are
# deliberately excluded. Only native views, value types and an inert fixture run.
xcrun swiftc -parse-as-library \
  Sources/Interface.swift Sources/TilingStyle.swift Sources/TilingInterface.swift Sources/Preferences.swift Sources/ScreenshotPreferences.swift Sources/Layouts.swift Sources/LayoutRestoration.swift Sources/GestureCore.swift \
  Sources/Tiling.swift Sources/TilingAdmission.swift Sources/TilingWorkspace.swift Sources/TilingPopoverGeometry.swift Sources/TilingController.swift Sources/TilingDeskKeeper.swift Sources/TilingWindowEngine.swift Sources/TilingSetups.swift Sources/TilingDesks.swift Sources/TilingShortcuts.swift Sources/TilingOverlays.swift Sources/TilingAXWorker.swift Sources/TilingObservation.swift Sources/TilingUndoHistory.swift \
  Tools/Showcase/ShowcaseModel.swift Tools/Showcase/Export.swift \
  -F /System/Library/PrivateFrameworks -framework SkyLight -o .build/showcase/export
.build/showcase/export "${1:-Design/Screenshots}" Brand/DeskWisp.icns
