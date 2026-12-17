#!/bin/bash
# Builds Switchboard.app (Apple silicon + Intel) and zips it. Runs on macOS.
set -euo pipefail
cd "$(dirname "$0")"

APP=Switchboard
VERSION="${VERSION:-1.0.0}"
OUT=build
BUNDLE="$OUT/$APP.app"

rm -rf "$OUT"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"

SDK=$(xcrun --sdk macosx --show-sdk-path)
for ARCH in arm64 x86_64; do
  xcrun swiftc -O -sdk "$SDK" -target "$ARCH-apple-macos13.0" \
    Sources/*.swift -o "$OUT/$APP-$ARCH"
done
lipo -create "$OUT/$APP-arm64" "$OUT/$APP-x86_64" -output "$BUNDLE/Contents/MacOS/$APP"

cp Resources/Info.plist "$BUNDLE/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "$VERSION" "$BUNDLE/Contents/Info.plist"
plutil -replace CFBundleVersion -string "${GITHUB_RUN_NUMBER:-1}" "$BUNDLE/Contents/Info.plist"
iconutil -c icns Resources/AppIcon.iconset -o "$BUNDLE/Contents/Resources/AppIcon.icns"

codesign --force --deep --sign - "$BUNDLE"
(cd "$OUT" && ditto -c -k --keepParent "$APP.app" "$APP.zip")
echo "Built $OUT/$APP.zip (version $VERSION)"
