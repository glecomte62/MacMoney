#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
osascript -e 'quit app "MacMoney"' 2>/dev/null || true
CONFIGURATION=Release scripts/build.sh
APP="$HOME/Library/Developer/Xcode/DerivedData/MacMoney-cli/Build/Products/Release/MacMoney.app"
rm -rf "/Applications/MacMoney.app"
cp -R "$APP" "/Applications/"
touch "/Applications/MacMoney.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/MacMoney.app" || true
echo "Installé : /Applications/MacMoney.app"
