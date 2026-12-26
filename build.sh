#!/bin/sh
# Builds Kambu.app (internal ID stays local.chatdock so data and keys carry over).  Usage: ./build.sh [install]
set -eu
cd "$(dirname "$0")"
swift build -c release
APP=build/Kambu.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
ICONS=build/Kambu.iconset
rm -rf "$ICONS"; mkdir -p "$ICONS"
for n in 16 32 128 256 512; do
    sips -z $n $n Assets/icon.png --out "$ICONS/icon_${n}x$n.png" >/dev/null
    sips -z $((n * 2)) $((n * 2)) Assets/icon.png --out "$ICONS/icon_${n}x$n@2x.png" >/dev/null
done
iconutil -c icns "$ICONS" -o "$APP/Contents/Resources/Kambu.icns"
rm -rf "$ICONS"
cp "$(swift build -c release --show-bin-path)/ChatDock" "$APP/Contents/MacOS/Kambu"
strip -x "$APP/Contents/MacOS/Kambu"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.chatdock</string>
  <key>CFBundleName</key><string>Kambu</string>
  <key>CFBundleIconFile</key><string>Kambu</string>
  <key>CFBundleExecutable</key><string>Kambu</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>3.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSMicrophoneUsageDescription</key><string>Kambu uses the microphone for dictation and voice chat.</string>
  <key>NSSpeechRecognitionUsageDescription</key><string>Kambu turns your speech into message text.</string>
  <!-- Allows plain-http servers such as localhost or a LAN box. -->
  <key>NSAppTransportSecurity</key><dict><key>NSAllowsArbitraryLoads</key><true/></dict>
</dict></plist>
PLIST
# Set SIGN_ID to a signing certificate to keep macOS permissions across rebuilds.
codesign --force --sign "${SIGN_ID:--}" "$APP"
echo "Built $PWD/$APP"
if [ "${1:-}" = install ]; then
    rm -rf /Applications/Kambu.app
    cp -R "$APP" /Applications/
    echo "Installed to /Applications/Kambu.app"
fi
