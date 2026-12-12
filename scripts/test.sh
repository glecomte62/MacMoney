#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild test \
  -project MacMoney.xcodeproj \
  -scheme MacMoney \
  -destination 'platform=macOS' \
  -derivedDataPath "$HOME/Library/Developer/Xcode/DerivedData/MacMoney-cli" \
  -quiet "$@"
echo "TESTS OK"
