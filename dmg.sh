#!/bin/sh
# Builds Kambu.app and packages it as build/Kambu-<version>.dmg.
set -eu
cd "$(dirname "$0")"
./build.sh
VERSION=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' build/Kambu.app/Contents/Info.plist)
DMG="build/Kambu-$VERSION.dmg"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R build/Kambu.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname Kambu -srcfolder "$STAGE" -format UDZO -ov "$DMG" >/dev/null
hdiutil verify "$DMG" >/dev/null
echo "Created $PWD/$DMG"
