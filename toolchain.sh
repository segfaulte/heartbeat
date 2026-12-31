#!/bin/bash
# Puts the Blood compiler this project is written for into .toolchain/. Give it a downloaded archive, or nothing
# to have it download one. Then it gets the packages that package.lock names.
set -euo pipefail
cd "$(dirname "$0")"
blood="0.0.23"
name="blood-$blood-macos-arm64.tar.gz"
into=".toolchain/toolchains/v$blood"
packages() { PATH="$PWD/.toolchain/bin:$PATH" BLOOD_TOOLCHAIN=local blood pkg fetch; }
if [ -x "$into/blood" ]; then echo "Blood $blood is already here"; packages; exit 0; fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
file="${1:-}"
if [ -z "$file" ]; then
    from="https://github.com/anomalyco/blood/releases/download/v$blood"
    curl -fL --progress-bar -o "$tmp/$name" "$from/$name"
    curl -fsSL -o "$tmp/sums" "$from/SHA256SUMS.txt"
    (cd "$tmp" && grep -E " [*]?$name\$" sums | shasum -a 256 -c - >/dev/null)
    file="$tmp/$name"
fi
mkdir -p "$tmp/x" "$into" .toolchain/bin
tar xzf "$file" -C "$tmp/x"
# The archive may hold its files in one folder.
root="$(dirname "$(find "$tmp/x" -maxdepth 3 -name blood -type f | head -1)")"
cp -R "$root/." "$into/"
ln -sfn "toolchains/v$blood" .toolchain/default
ln -sfn ../default/blood .toolchain/bin/blood
echo "Blood $blood is in $PWD/$into"
packages
