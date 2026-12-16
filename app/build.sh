#!/bin/sh
# Build "a7 III Cine.app" — native SwiftUI, no deps. Usage: sh build.sh [RUN_SH_PATH] [OUTPUT_DIR]
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
RUN_SH="${1:-$HOME/a7iii-encoder-mods/run.sh}"
OUT_DIR="${2:-$HERE}"
APP="$OUT_DIR/a7 III Cine.app"
BIN="$APP/Contents/MacOS/a7IIICine"

# point the app at this clone's run.sh
SRC="$HERE/Sources/main.swift"
TMP="$(mktemp -d)"
sed "s#^let RUN_SH = .*#let RUN_SH = \"$RUN_SH\"#" "$SRC" > "$TMP/main.swift"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>a7 III Cine</string>
  <key>CFBundleDisplayName</key><string>a7 III Cine</string>
  <key>CFBundleIdentifier</key><string>com.amjadnab.a7iiicine</string>
  <key>CFBundleVersion</key><string>0.4.0</string>
  <key>CFBundleShortVersionString</key><string>0.4.0</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleExecutable</key><string>a7IIICine</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.video</string>
</dict></plist>
PLIST
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "compiling…"
swiftc -O -parse-as-library -framework SwiftUI -framework AppKit \
  -target arm64-apple-macos14.0 \
  -o "$BIN" "$TMP/main.swift"

codesign --force --sign - "$APP" 2>/dev/null || echo "(ad-hoc sign skipped)"
rm -rf "$TMP"
echo "built: $APP"
