#!/bin/zsh
# Crée l'installeur dist/MacMoney-<version>.dmg : app signée (certificat local s'il existe), lien
# Applications, LISEZ-MOI et notice PDF, fenêtre mise en page avec un fond (scripts/dmg).
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIGURATION=Release scripts/build.sh
APP="$HOME/Library/Developer/Xcode/DerivedData/MacMoney-cli/Build/Products/Release/MacMoney.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
VOLNAME="Mac Money 2026"
NOTICE="docs/notice/Mac Money 2026 - Notice d'utilisation.pdf"

STAGE=$(mktemp -d)
MOUNT=$(mktemp -d)
RW="$STAGE/../MacMoney-rw-$$.dmg"
DEVICE=""
cleanup() {
  [[ -n "$DEVICE" ]] && hdiutil detach "$DEVICE" -force >/dev/null 2>&1 || true
  rm -rf "$STAGE" "$MOUNT" "$RW"
}
trap cleanup EXIT

mkdir "$STAGE/content"
cp -R "$APP" "$STAGE/content/"
# Même signature que scripts/install.sh : le trousseau reconnaît l'app d'une version à l'autre.
IDENTITY="Mac Money (signature locale)"
if security find-identity -p codesigning | grep -q "\"$IDENTITY\""; then
  codesign --force --deep --sign "$IDENTITY" --timestamp=none "$STAGE/content/MacMoney.app"
  echo "Signée : $IDENTITY"
else
  codesign --force --deep --sign - "$STAGE/content/MacMoney.app"
  echo "Certificat « $IDENTITY » absent : signature ad hoc."
fi
codesign --verify --deep "$STAGE/content/MacMoney.app"
ln -s /Applications "$STAGE/content/Applications"
cp scripts/LISEZ-MOI.txt "$STAGE/content/LISEZ-MOI.txt"
[[ -f "$NOTICE" ]] && cp "$NOTICE" "$STAGE/content/Notice d'utilisation.pdf"
mkdir "$STAGE/content/.background"
cp scripts/dmg/background.tiff "$STAGE/content/.background/background.tiff"

hdiutil create -volname "$VOLNAME" -srcfolder "$STAGE/content" -fs HFS+ -format UDRW -ov "$RW" >/dev/null
DEVICE=$(hdiutil attach "$RW" -readwrite -noverify -noautoopen -nobrowse -mountpoint "$MOUNT" | awk '/Apple_HFS/ {print $1}')

# Icône du volume = icône de l'app
if [[ -f "$MOUNT/MacMoney.app/Contents/Resources/AppIcon.icns" ]]; then
  cp "$MOUNT/MacMoney.app/Contents/Resources/AppIcon.icns" "$MOUNT/.VolumeIcon.icns"
  xcrun SetFile -a C "$MOUNT" 2>/dev/null || true
fi

# Mise en page de la fenêtre (Finder par AppleScript ; sans autorisation, l'installeur reste valable sans mise en page)
if osascript - "$MOUNT" <<'APPLESCRIPT' >/dev/null 2>&1
on run argv
  set mountPath to POSIX file (item 1 of argv) as alias
  tell application "Finder"
    open mountPath
    set w to container window of mountPath
    set current view of w to icon view
    set toolbar visible of w to false
    set statusbar visible of w to false
    try
      set pathbar visible of w to false
    end try
    set bounds of w to {200, 120, 860, 608}
    set opts to icon view options of w
    set arrangement of opts to not arranged
    set icon size of opts to 96
    set text size of opts to 12
    set background picture of opts to file ".background:background.tiff" of mountPath
    set position of item "MacMoney.app" of mountPath to {165, 160}
    set position of item "Applications" of mountPath to {495, 160}
    set position of item "LISEZ-MOI.txt" of mountPath to {250, 350}
    try
      set position of item "Notice d'utilisation.pdf" of mountPath to {410, 350}
    end try
    update mountPath without registering applications
    delay 1
    close w
  end tell
end run
APPLESCRIPT
then
  echo "Fenêtre mise en page."
else
  echo "Mise en page de la fenêtre impossible (autorisation Finder refusée ?) : installeur sans fond."
fi

rm -rf "$MOUNT/.fseventsd" "$MOUNT/.Trashes"
sync
hdiutil detach "$DEVICE" >/dev/null && DEVICE=""
mkdir -p dist
DMG="dist/MacMoney-$VERSION.dmg"
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -ov -o "$DMG" >/dev/null
hdiutil verify "$DMG" >/dev/null && echo "Vérifié."
echo "Installeur : $PWD/$DMG"
