#!/usr/bin/env bash
# Build the Release configuration for the simulator (no signing), then verify
# that test hooks are compiled out (#22) and the privacy manifest is bundled (#23).
set -euo pipefail

cd "$(dirname "$0")/.."

DERIVED="build/ReleaseDerivedData"
APP="$DERIVED/Build/Products/Release-iphonesimulator/ToothBrushHero.app"

echo "== plist lint =="
plutil -lint ToothBrushHero/PrivacyInfo.xcprivacy

echo "== Release build (simulator, unsigned) =="
xcodebuild build \
  -project ToothBrushHero.xcodeproj \
  -scheme ToothBrushHero \
  -configuration Release \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO \
  -quiet

if [ ! -f "$APP/ToothBrushHero" ]; then
  echo "Release binary not found: $APP/ToothBrushHero" >&2
  exit 1
fi

if [ ! -f "$APP/PrivacyInfo.xcprivacy" ]; then
  echo "FAIL: PrivacyInfo.xcprivacy is missing from the app bundle" >&2
  exit 1
fi
echo "OK: PrivacyInfo.xcprivacy is bundled"

# Read from a process substitution, not a pipe: with pipefail, `grep -q` exiting
# early can SIGPIPE `strings` and turn a real match into a false "clean".
if grep -q "ZP_UI_TEST_" < <(strings "$APP/ToothBrushHero"); then
  echo "FAIL: Release binary still contains ZP_UI_TEST_ hook strings" >&2
  exit 1
fi
echo "OK: Release binary contains no ZP_UI_TEST_ hooks"
