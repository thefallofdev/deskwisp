#!/bin/zsh
# Redraws Brand/DeskWisp.icns from the mark in Sources/TilingStyle.swift.
set -euo pipefail
cd "${0:A:h:h}"
set_folder=".build/icon/DeskWisp.iconset"
rm -rf "$set_folder"; mkdir -p "$set_folder"
xcrun swiftc Sources/TilingStyle.swift Tools/AppIcon/main.swift -o .build/icon/draw
.build/icon/draw "$set_folder"
cp "$set_folder/icon_512x512@2x.png" Brand/DeskWisp-icon.png
# macOS frames tiles this small in grey. It scales the larger ones cleanly.
rm "$set_folder"/icon_16x16* "$set_folder"/icon_32x32*
/usr/bin/iconutil -c icns "$set_folder" -o Brand/DeskWisp.icns
