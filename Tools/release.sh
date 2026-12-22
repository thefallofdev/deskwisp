#!/bin/zsh
# Builds the current main commit and publishes it as a GitHub release.
# install.sh always installs the newest one.
set -euo pipefail
cd "${0:A:h:h}"
gh="$(command -v gh || git config --local --get deskwisp.githubCli)"
version="$(/usr/bin/defaults read "$PWD/Info" CFBundleShortVersionString)"
[[ -z "$(git status --porcelain)" ]] || { print -u2 "Commit or set aside local changes first."; exit 1; }
[[ "$("$gh" api repos/{owner}/{repo}/commits/main --jq .sha)" == "$(git rev-parse HEAD)" ]] || { print -u2 "Release from the merged main commit."; exit 1; }

output=".build/release"
rm -rf "$output"; mkdir -p "$output"
./build.sh "$output/DeskWisp.app"
# A personal certificate would show its owner's name and email in every download.
if [[ "$(/usr/bin/codesign -dvv "$output/DeskWisp.app" 2>&1 | sed -n 's/^Authority=//p')" != "DeskWisp" ]]; then
    print -u2 "Releases are signed only with DeskWisp's own certificate."; exit 1
fi
/usr/bin/codesign --verify --deep --strict "$output/DeskWisp.app"
/usr/bin/ditto -c -k --keepParent "$output/DeskWisp.app" "$output/DeskWisp.zip"
(cd "$output" && shasum -a 256 DeskWisp.zip > DeskWisp.zip.sha256)
"$gh" release create "v$version" "$output/DeskWisp.zip" "$output/DeskWisp.zip.sha256" \
    --target "$(git rev-parse HEAD)" --title "DeskWisp $version" --notes "${1:-See VALIDATION.md for what was tested.}"
