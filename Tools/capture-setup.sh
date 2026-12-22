#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p .build/setup
xcrun swiftc Sources/PermissionGuideGeometry.swift Sources/PermissionGuideViews.swift Tools/SetupPreview/main.swift -o .build/setup/export
.build/setup/export "${1:-Design/Screenshots}" Brand/DeskWisp.icns
