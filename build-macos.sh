#!/usr/bin/env bash
# PasPackageBroker.  Copyright (C) 2026 Tony Stone.  SPDX-License-Identifier: 0BSD
# Builds the window for macOS and puts it into an application bundle,
# "dist/<product name>.app".  Options are passed on to lazbuild.
#
# Lazarus is looked for in ~/Developer/lazarus; set LAZARUS_DIR for another.
set -euo pipefail
cd "$(dirname "$0")"
LAZARUS_DIR=${LAZARUS_DIR:-$HOME/Developer/lazarus}
export LAZBUILD=${LAZBUILD:-$LAZARUS_DIR/lazbuild}
product=$(sed -n "s/^  ProductName = '\([^']*\)';/\1/p" src/pccommon.pas)
name=$(sed -n "s/^  WindowName = '\([^']*\)';/\1/p" src/pccommon.pas)
[[ -n "$product" && -n "$name" ]]
version=$(tr -d '[:space:]' < VERSION)
# The oldest macOS the program will start on.  Only 15 has been run.  A
# program linked for a system before 10.14 is never shown dark.
MIN_MACOS=11.0
app="dist/$product.app"

# First, so a build that fails leaves nothing that looks like its result.
rm -rf "$app" dist/icon.iconset
./build-window.sh --ws=cocoa "--opt=-WM$MIN_MACOS" "$@"

mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" dist/icon.iconset
cp "bin/$name" "$app/Contents/MacOS/"
for size in 16 32 128 256 512; do
  sips -z $size $size icons/ppb.png --out dist/icon.iconset/icon_${size}x${size}.png >/dev/null
done
iconutil -c icns dist/icon.iconset -o "$app/Contents/Resources/$name.icns"
rm -rf dist/icon.iconset
# No NSPrincipalClass: the LCL sets up the application object itself.
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>$product</string>
  <key>CFBundleExecutable</key>
  <string>$name</string>
  <key>CFBundleIdentifier</key>
  <string>io.github.tonystone31.paspackagebroker</string>
  <key>CFBundleIconFile</key>
  <string>$name</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleShortVersionString</key>
  <string>$version</string>
  <key>CFBundleVersion</key>
  <string>$version</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_MACOS</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
PLIST
ls -d "$app"
