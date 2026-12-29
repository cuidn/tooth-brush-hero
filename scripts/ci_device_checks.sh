#!/usr/bin/env bash
# Verify that DEVELOPMENT_TEAM resolves from Config/Local.xcconfig and that the
# app compiles for the iOS device SDK (generic/platform=iOS).
#
# The real Config/Local.xcconfig (if present) is backed up, replaced with a
# dummy Team ID for the duration of the checks, and restored on exit. No
# tracked file is modified. Requires macOS with Xcode; used by the GitHub
# device-build job and the local macOS pipeline stage.
set -euo pipefail

cd "$(dirname "$0")/.."

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "FAIL: xcodebuild not found; device checks need macOS with Xcode." >&2
  exit 1
fi

LOCAL_CONFIG="Config/Local.xcconfig"
if ! git check-ignore -q -- "$LOCAL_CONFIG" 2>/dev/null; then
  echo "FAIL: $LOCAL_CONFIG is not gitignored; refusing to write a dummy Team ID." >&2
  exit 1
fi

mkdir -p build

HAD_LOCAL_CONFIG=0
BACKUP=""
if [ -f "$LOCAL_CONFIG" ]; then
  BACKUP="$(mktemp "${TMPDIR:-/tmp}/toothbrushhero-local-xcconfig.XXXXXX")"
  chmod 600 "$BACKUP"
  if ! cp "$LOCAL_CONFIG" "$BACKUP"; then
    echo "FAIL: could not back up $LOCAL_CONFIG; aborting." >&2
    exit 1
  fi
  HAD_LOCAL_CONFIG=1
  echo "Backed up existing $LOCAL_CONFIG (it will be restored on exit)."
fi

cleanup() {
  local status=$?
  if [ "$HAD_LOCAL_CONFIG" -eq 1 ] && [ -f "$BACKUP" ]; then
    if ! mv -f "$BACKUP" "$LOCAL_CONFIG"; then
      echo "FAIL: could not restore $LOCAL_CONFIG; backup kept at $BACKUP" >&2
      status=1
    fi
  else
    rm -f "$LOCAL_CONFIG"
  fi
  exit "$status"
}
trap cleanup EXIT

umask 077
cat > "$LOCAL_CONFIG" <<'CONFIG'
// Temporary dummy signing config written by scripts/ci_device_checks.sh.
// The real local config, if any, is restored when the script exits.
DEVELOPMENT_TEAM = TESTTEAM01
CONFIG

echo "== Real-device build settings (dummy Team ID) =="
if ! xcodebuild -showBuildSettings \
  -project ToothBrushHero.xcodeproj \
  -scheme ToothBrushHero \
  -configuration Debug \
  -destination 'generic/platform=iOS' \
  > build/device-settings.log 2>&1; then
  echo "FAIL: xcodebuild -showBuildSettings failed." >&2
  tail -40 build/device-settings.log >&2 || true
  exit 1
fi

if ! grep -Eq '^[[:space:]]*DEVELOPMENT_TEAM = TESTTEAM01$' build/device-settings.log; then
  echo "FAIL: DEVELOPMENT_TEAM did not resolve from $LOCAL_CONFIG." >&2
  grep -n 'DEVELOPMENT_TEAM' build/device-settings.log | head -5 >&2 || true
  exit 1
fi
if ! grep -Eq '^[[:space:]]*PLATFORM_NAME = iphoneos$' build/device-settings.log; then
  echo "FAIL: build settings did not target the iOS device platform (PLATFORM_NAME = iphoneos)." >&2
  exit 1
fi
echo "OK: DEVELOPMENT_TEAM resolves to the dummy Team ID for generic/platform=iOS."

echo "== Unsigned device build (generic/platform=iOS) =="
if ! xcodebuild build \
  -project ToothBrushHero.xcodeproj \
  -scheme ToothBrushHero \
  -configuration Debug \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/DeviceDerivedData \
  CODE_SIGNING_ALLOWED=NO \
  > build/device-build.log 2>&1; then
  echo "FAIL: device build failed." >&2
  tail -60 build/device-build.log >&2 || true
  exit 1
fi

APP="build/DeviceDerivedData/Build/Products/Debug-iphoneos/ToothBrushHero.app"
if [ ! -f "$APP/ToothBrushHero" ]; then
  echo "FAIL: device binary not found at $APP/ToothBrushHero." >&2
  exit 1
fi

echo "OK: app compiled for the iPhone SDK (Debug-iphoneos)."
echo "DEVICE CHECKS: PASS"
