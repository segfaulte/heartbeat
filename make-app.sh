#!/bin/zsh
# Builds the app, which is called Heartbeat. Its file is build/Seahawk.app unless APP names another one.
# The identifier and data folder keep the first name of the project, so songs and settings stay.
set -e
cd "${0:A:h}"
export PATH="$PWD/.toolchain/bin:$PATH" BLOOD_TOOLCHAIN=local
mkdir -p build
blood build seahawk.main -o build/seahawk
bundle="${APP:-build/Seahawk.app}"
app="$bundle/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
# A running copy keeps its own file, so building never disturbs it.
rm -f "$app/MacOS/Seahawk"
cp build/seahawk "$app/MacOS/Seahawk"
[[ -f native/icon.icns ]] && cp native/icon.icns "$app/Resources/"
# The licenses of Heartbeat, and of the parts of Blood that are built into it.
mkdir -p "$app/Resources/licenses"
cp -f LICENSE "$app/Resources/licenses/Heartbeat.txt"
for f in LICENSE THIRD-PARTY-NOTICES.md UNICODE-LICENSE.txt; do cp -f ".toolchain/default/$f" "$app/Resources/licenses/Blood-$f"; done
cat > "$app/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.seahawk.app</string>
<key>CFBundleName</key><string>Heartbeat</string>
<key>CFBundleDisplayName</key><string>Heartbeat</string>
<key>CFBundleExecutable</key><string>Seahawk</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$(<VERSION)</string>
<key>CFBundleVersion</key><string>$(<VERSION)</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.music</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
codesign --force -s - "$bundle"
echo "Built $bundle"
