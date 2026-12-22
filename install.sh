#!/bin/zsh
# Installs or updates DeskWisp from its latest release:
#
#   curl -fsSL https://raw.githubusercontent.com/thefallofdev/deskwisp/main/install.sh | zsh
#
# Settings are kept. An account that cannot write to /Applications gets the app
# in its own Applications folder. DESKWISP_INSTALL_DIR installs elsewhere without quitting,
# opening or changing permissions for the copy in use.
set -euo pipefail

repo="thefallofdev/deskwisp"
releases="https://github.com/$repo/releases/latest/download"
bundle="local.andrew.deskwisp"
shared="/Applications"
personal="$HOME/Applications"

fail() { print -u2 -- "DeskWisp was not installed. $1"; exit 1; }
requirement() { /usr/bin/codesign -d -r- "$1" 2>/dev/null | sed -n 's/^designated => //p'; }
adhoc() { /usr/bin/codesign -dv "$1" 2>&1 | grep -q '^Signature=adhoc'; }

# While the repository is private, a signed-in GitHub CLI is used instead.
download() {
    local file
    for file in DeskWisp.zip DeskWisp.zip.sha256; do
        curl -fsSL --retry 2 -o "$work/$file" "$releases/$file" 2>/dev/null && continue
        command -v gh >/dev/null && gh release download --repo "$repo" --pattern 'DeskWisp.zip*' --dir "$work" --clobber 2>/dev/null
        return
    done
}

install_deskwisp() {
    [[ "$(uname -m)" == "arm64" ]] || fail "It needs a Mac with Apple silicon."
    (( $(sw_vers -productVersion | cut -d. -f1) >= 27 )) || fail "It needs macOS 27."

    local trial="${DESKWISP_INSTALL_DIR:-}"
    local folder="${trial:-$shared}"
    # Updates stay where the app already is, so macOS keeps its permission.
    if [[ -z "$trial" ]] && [[ ! -w "$shared" || ( -d "$personal/DeskWisp.app" && ! -d "$shared/DeskWisp.app" ) ]]; then
        folder="$personal"
        mkdir -p "$folder" || fail "This account cannot create $folder."
        [[ -d "$shared/DeskWisp.app" ]] && print "Another copy is in $shared. Use the one in $folder; an administrator can remove the other."
    fi
    [[ -d "$folder" && -w "$folder" ]] || fail "This account cannot write to $folder."
    local target="$folder/DeskWisp.app" staged="$folder/.DeskWisp-new.app" previous="$folder/.DeskWisp-previous.app"

    work="$(mktemp -d)"
    trap 'rm -rf "$work"' EXIT
    print "Downloading DeskWisp…"
    download || fail "The download did not finish. Check your connection and try again."
    (cd "$work" && shasum -a 256 --check --status DeskWisp.zip.sha256) || fail "The download is damaged."
    /usr/bin/ditto -x -k "$work/DeskWisp.zip" "$work/new"
    /usr/bin/codesign --verify --deep --strict -R="identifier \"$bundle\" and anchor apple generic" "$work/new/DeskWisp.app" 2>/dev/null \
        || fail "The app’s signature is not valid."

    # Older builds were signed ad hoc. macOS keeps showing their permission as
    # on although it no longer applies, so it is cleared once for the new one.
    local clear_permission=0 copy
    if [[ -z "$trial" && "$(requirement "$target")" != "$(requirement "$work/new/DeskWisp.app")" ]]; then
        for copy in "$target" ${(f)"$(mdfind "kMDItemCFBundleIdentifier == '$bundle'" 2>/dev/null)"}; do
            [[ -d "$copy" ]] && adhoc "$copy" && clear_permission=1
        done
    fi

    rm -rf "$staged" "$previous"
    /usr/bin/ditto "$work/new/DeskWisp.app" "$staged"
    if [[ -z "$trial" ]] && pkill -x DeskWisp; then
        for _ in {1..50}; do pgrep -x DeskWisp >/dev/null || break; sleep 0.1; done
    fi
    [[ -d "$target" ]] && mv "$target" "$previous"
    if ! mv "$staged" "$target"; then
        [[ -d "$previous" ]] && mv "$previous" "$target"
        fail "The previous version is still in place."
    fi
    rm -rf "$previous"

    local version="$(/usr/bin/defaults read "$target/Contents/Info" CFBundleShortVersionString)"
    print "DeskWisp $version is installed in $folder."
    [[ -z "$trial" ]] || return 0
    (( clear_permission )) && tccutil reset Accessibility "$bundle" >/dev/null 2>&1 || true
    open "$target"
    print "If it needs permission, DeskWisp opens the right page and shows you what to drag."
}

install_deskwisp
