#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
osascript -e 'quit app "MacMoney"' 2>/dev/null || true
CONFIGURATION=Release scripts/build.sh
APP="$HOME/Library/Developer/Xcode/DerivedData/MacMoney-cli/Build/Products/Release/MacMoney.app"
rm -rf "/Applications/MacMoney.app"
cp -R "$APP" "/Applications/"
# Signature stable (certificat local « Mac Money (signature locale) » du trousseau de session) : le trousseau
# reconnaît l'app d'une version à l'autre et « Toujours autoriser » reste valable. Sans ce certificat : ad hoc.
IDENTITY="Mac Money (signature locale)"
if security find-identity -p codesigning | grep -q "\"$IDENTITY\""; then
  codesign --force --deep --sign "$IDENTITY" --timestamp=none "/Applications/MacMoney.app"
  codesign --verify "/Applications/MacMoney.app"
  echo "Signée : $IDENTITY"
else
  echo "Certificat « $IDENTITY » absent : signature ad hoc (le trousseau redemandera l'accès)."
fi
touch "/Applications/MacMoney.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/MacMoney.app" || true
echo "Installé : /Applications/MacMoney.app"
