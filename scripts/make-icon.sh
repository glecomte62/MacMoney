#!/bin/zsh
# Régénère l'icône de l'application (PNG + Contents.json) depuis AppIconArt.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/MacMoney/Assets.xcassets/AppIcon.appiconset"
xcodegen generate --quiet
TEST_RUNNER_MM_ICON_OUT="$OUT" xcodebuild test \
  -project MacMoney.xcodeproj -scheme MacMoney -destination 'platform=macOS' \
  -derivedDataPath "$HOME/Library/Developer/Xcode/DerivedData/MacMoney-cli" \
  -quiet -only-testing:MacMoneyTests/AppIconExportTests/testExport
ls -l "$OUT"
echo "ICÔNE OK"
