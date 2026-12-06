#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild test \
  -project Comptes95.xcodeproj \
  -scheme Comptes95 \
  -destination 'platform=macOS' \
  -derivedDataPath "$HOME/Library/Developer/Xcode/DerivedData/Comptes95-cli" \
  -quiet "$@"
echo "TESTS OK"
