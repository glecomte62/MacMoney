#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIGURATION=Release scripts/build.sh
APP="$HOME/Library/Developer/Xcode/DerivedData/Comptes95-cli/Build/Products/Release/Comptes95.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp scripts/LISEZ-MOI.txt "$STAGE/LISEZ-MOI.txt"
mkdir -p dist
DMG="dist/Comptes95-$VERSION.dmg"
hdiutil create -volname "Comptes 95 $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
echo "Installeur : $PWD/$DMG"
