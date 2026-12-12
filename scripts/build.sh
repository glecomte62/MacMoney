#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild build \
  -project MacMoney.xcodeproj \
  -scheme MacMoney \
  -configuration "${CONFIGURATION:-Debug}" \
  -destination 'platform=macOS' \
  -derivedDataPath "$HOME/Library/Developer/Xcode/DerivedData/MacMoney-cli" \
  -quiet
echo "BUILD OK: $HOME/Library/Developer/Xcode/DerivedData/MacMoney-cli/Build/Products/${CONFIGURATION:-Debug}/MacMoney.app"
