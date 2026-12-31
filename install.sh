#!/bin/bash
# Gets Heartbeat from GitHub and puts it in the Applications folder of this Mac.
#
#   curl -fsSL https://raw.githubusercontent.com/segfaulte/heartbeat/main/install.sh | bash
#
# It takes the newest ready-made app. Without one, or with HEARTBEAT_SOURCE=1, it builds the app from the
# source code, which also downloads the Blood compiler (130 MB) into a temporary folder.
# HEARTBEAT_DIR=<folder> installs somewhere else.
set -euo pipefail

main() {
    repo="segfaulte/heartbeat"
    blood="0.0.23"
    say() { printf '\033[1;31m♥\033[0m %s\n' "$1"; }
    die() { printf 'Heartbeat was not installed: %s\n' "$1" >&2; exit 1; }

    [ "$(uname -s)" = Darwin ] || die "it runs on a Mac only."
    [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = 1 ] || die "it needs a Mac with Apple silicon."
    [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || die "it needs macOS 15 or later."

    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT

    # The checksum has to name the file and match it.
    check() { (cd "$tmp" && grep -E " [*]?$1\$" "$2" | shasum -a 256 -c - >/dev/null 2>&1) || die "the download of $1 is damaged. Please try again."; }

    app=""
    if [ -z "${HEARTBEAT_SOURCE:-}" ]; then
        from="https://github.com/$repo/releases/latest/download"
        if curl -fsSL -o "$tmp/SHA256SUMS.txt" "$from/SHA256SUMS.txt" 2>/dev/null; then
            say "Downloading Heartbeat"
            curl -fL --progress-bar -o "$tmp/Heartbeat.zip" "$from/Heartbeat.zip" || die "the download stopped."
            check Heartbeat.zip SHA256SUMS.txt
            ditto -x -k "$tmp/Heartbeat.zip" "$tmp/out"
            app="$tmp/out/Heartbeat.app"
        fi
    fi

    if [ -z "$app" ]; then
        xcode-select -p >/dev/null 2>&1 || die "building it needs Apple's command line tools. Run: xcode-select --install"
        say "Downloading the source code"
        mkdir -p "$tmp/src"
        curl -fsSL "https://github.com/$repo/archive/refs/heads/main.tar.gz" | tar xz -C "$tmp/src" --strip-components 1 || die "could not get the source code."
        say "Downloading the Blood compiler"
        name="blood-$blood-macos-arm64.tar.gz"
        from="https://github.com/anomalyco/blood/releases/download/v$blood"
        curl -fsSL -o "$tmp/BLOOD.txt" "$from/SHA256SUMS.txt" || die "could not get the compiler."
        curl -fL --progress-bar -o "$tmp/$name" "$from/$name" || die "could not get the compiler."
        check "$name" BLOOD.txt
        "$tmp/src/toolchain.sh" "$tmp/$name"
        say "Building"
        APP="$tmp/Heartbeat.app" "$tmp/src/make-app.sh" >"$tmp/log" 2>&1 || { tail -20 "$tmp/log" >&2; die "the build failed."; }
        app="$tmp/Heartbeat.app"
    fi

    codesign --verify "$app" 2>/dev/null || die "the app is damaged."
    dir="${HEARTBEAT_DIR:-/Applications}"
    [ -n "${HEARTBEAT_DIR:-}" ] || [ -w "$dir" ] || dir="$HOME/Applications"
    mkdir -p "$dir"
    # The old copy goes only once the new one is in place. One that is running keeps its own files.
    rm -rf "$dir/.Heartbeat.new"
    ditto "$app" "$dir/.Heartbeat.new"
    rm -rf "$dir/Heartbeat.app"
    mv "$dir/.Heartbeat.new" "$dir/Heartbeat.app"
    say "Heartbeat is in $dir. Open it with: open \"$dir/Heartbeat.app\""
    say "It writes music with an agent you have on this Mac: Codex, Claude Code or OpenCode. Choose it under Setup."
}

main "$@"
