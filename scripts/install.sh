#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
osascript -e 'quit app "MacMoney"' 2>/dev/null || true
CONFIGURATION=Release scripts/build.sh
APP="$HOME/Library/Developer/Xcode/DerivedData/MacMoney-cli/Build/Products/Release/MacMoney.app"
rm -rf "/Applications/MacMoney.app"
cp -R "$APP" "/Applications/"
# Signature par le certificat local « Mac Money (signature locale) » s'il existe, sinon ad hoc. Elle ne suffit pas
# au Trousseau (partition = empreinte de chaque version) : la clé Enable Banking passe par /usr/bin/security (2.35.1).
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
