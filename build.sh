#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
app="${1:-DeskWisp.app}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
xcrun swiftc Sources/*.swift Tests/SelfTests.swift -O -o "$app/Contents/MacOS/DeskWisp" -F /System/Library/PrivateFrameworks -framework SkyLight
cp Brand/DeskWisp.icns "$app/Contents/Resources/DeskWisp.icns"
cp Info.plist "$app/Contents/Info.plist"
cp -R Licenses "$app/Contents/Resources/"
/usr/bin/codesign --force --sign - "$app"
"$app/Contents/MacOS/DeskWisp" --self-test
