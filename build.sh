#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
app="${1:-DeskWisp.app}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
xcrun swiftc Sources/*.swift Tests/SelfTests.swift -O -o "$app/Contents/MacOS/DeskWisp" -F /System/Library/PrivateFrameworks -framework SkyLight
cp Brand/DeskWisp.icns "$app/Contents/Resources/DeskWisp.icns"
cp Info.plist "$app/Contents/Info.plist"
cp -R Licenses "$app/Contents/Resources/"
# macOS ties Device Control to the signature. A stable identity lets the grant
# survive rebuilds; ad hoc signing asks for it again each time.
# DeskWisp's own certificate names no person, so releases use it when this Mac has it.
identity="${DESKWISP_SIGNING_IDENTITY:-$(git config --local --get deskwisp.signingIdentity || true)}"
keychain="$HOME/Library/Keychains/deskwisp-signing.keychain-db"
from=()
if [[ -z "$identity" && -f "$keychain" ]]; then
    /usr/bin/security unlock-keychain -p "$(/usr/bin/security find-generic-password -a deskwisp-signing -s 'DeskWisp signing keychain' -w)" "$keychain"
    identity="$(/usr/bin/security find-identity -p codesigning "$keychain" | awk '/"DeskWisp"/ { print $2; exit }')"
    from=(--keychain "$keychain")
fi
if [[ -z "$identity" ]]; then
    identity="$(/usr/bin/security find-identity -v -p codesigning | awk '/"(Developer ID Application|Apple Development): / { print $2; exit }')"
fi
if [[ -n "$identity" && "$identity" != "-" ]]; then
    /usr/bin/codesign --force --timestamp=none $from --sign "$identity" "$app"
    echo "Signed with a stable identity. The Device Control grant carries over to later builds."
else
    /usr/bin/codesign --force --sign - "$app"
    echo "Signed ad hoc. macOS may ask for Device Control again after each build."
fi
"$app/Contents/MacOS/DeskWisp" --self-test
