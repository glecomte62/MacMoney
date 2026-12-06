#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
osascript -e 'quit app "Comptes95"' 2>/dev/null || true
CONFIGURATION=Release scripts/build.sh
APP="$HOME/Library/Developer/Xcode/DerivedData/Comptes95-cli/Build/Products/Release/Comptes95.app"
rm -rf "/Applications/Comptes95.app"
cp -R "$APP" "/Applications/"
touch "/Applications/Comptes95.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/Comptes95.app" || true
echo "Installé : /Applications/Comptes95.app"
