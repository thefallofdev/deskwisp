#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p .build/showcase
# The shipping AppModel, event controller, Space switcher and entry point are
# deliberately excluded. Only native views, value types and an inert fixture run.
xcrun swiftc -parse-as-library \
  Sources/Interface.swift Sources/Preferences.swift Sources/ScreenshotPreferences.swift Sources/Layouts.swift Sources/LayoutRestoration.swift \
  Tools/Showcase/ShowcaseModel.swift Tools/Showcase/Export.swift \
  -o .build/showcase/export
.build/showcase/export "${1:-Design/Screenshots}" Brand/DeskWisp.icns
