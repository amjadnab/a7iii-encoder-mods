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
sed "s#^let RUN_SH_BUILTIN = .*#let RUN_SH_BUILTIN = \"$RUN_SH\"#" "$SRC" > "$TMP/main.swift"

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
  <key>CFBundleIconFile</key><string>AppIcon</string>
</dict></plist>
PLIST
printf 'APPL????' > "$APP/Contents/PkgInfo"

# app icon: render 1024 PNG, scale into an .iconset, pack .icns
echo "icon…"
ICONSET="$TMP/AppIcon.iconset"; mkdir -p "$ICONSET"
swift "$HERE/gen_icon.swift" "$TMP/icon1024.png" >/dev/null
for s in 16 32 64 128 256 512; do
  sips -z $s $s "$TMP/icon1024.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null 2>&1
  d=$((s*2)); sips -z $d $d "$TMP/icon1024.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null 2>&1
done
cp "$TMP/icon1024.png" "$ICONSET/icon_512x512@2x.png"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns" 2>/dev/null \
  && echo "  icon packed" || echo "  (iconutil failed — no icon)"

echo "compiling…"
swiftc -O -parse-as-library -framework SwiftUI -framework AppKit \
  -target arm64-apple-macos14.0 \
  -o "$BIN" "$TMP/main.swift"

codesign --force --sign - "$APP" 2>/dev/null || echo "(ad-hoc sign skipped)"
rm -rf "$TMP"
echo "built: $APP"
