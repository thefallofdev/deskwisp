#!/bin/zsh
# Docks and undocks a pretend Mac. The shipping tiling controller runs against
# made-up displays, desktops and windows, so no real window is read or moved.
set -euo pipefail
cd "${0:A:h:h}"
output=".build/simulation"
rm -rf "$output/Sources"; mkdir -p "$output/Sources"
cp Sources/{Preferences,Layouts,LayoutRestoration,GestureCore}.swift Sources/Tiling*.swift "$output/Sources/"
rm "$output/Sources/TilingInterface.swift"
/usr/bin/python3 -I Tools/DeskSimulation/prepare.py "$output/Sources"
xcrun swiftc -parse-as-library "$output/Sources/"*.swift Tools/DeskSimulation/*.swift -F /System/Library/PrivateFrameworks -framework SkyLight -o "$output/simulate"
# Each scenario has its own process and mostly waits, so they run together.
results=0; jobs=()
for scenario in $("$output/simulate" --list); do "$output/simulate" "$scenario" & jobs+=($!); done
for job in $jobs; do wait $job || results=1; done
exit $results
