#!/usr/bin/env bash
# Build the app and run the UI smoke tests on an available iPhone simulator.
# Used by GitHub Actions (macos-15 runner) and usable locally on a Mac.
set -euo pipefail

cd "$(dirname "$0")/.."

mkdir -p build
rm -rf build/TestResults.xcresult

echo "== Xcode =="
xcodebuild -version

# Pick a simulator that exists on this runner. Prefer recent iPhone models.
SIM_NAME="$(python3 - <<'PY'
import json, subprocess

data = json.loads(
    subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"])
)
names = []
for runtime, devices in data.get("devices", {}).items():
    if "iOS" not in runtime:
        continue
    for device in devices:
        if device.get("isAvailable", True) and device["name"].startswith("iPhone"):
            names.append(device["name"])

names = sorted(set(names))
preferred = [
    "iPhone 16 Pro", "iPhone 16", "iPhone 15 Pro", "iPhone 15",
    "iPhone 17 Pro", "iPhone 14 Pro", "iPhone 16 Plus",
]
for name in preferred:
    if name in names:
        print(name)
        break
else:
    print(names[0] if names else "iPhone 16 Pro")
PY
)"
SIM_NAME="$(printf '%s' "$SIM_NAME" | tr -d '\r\n')"
echo "Selected simulator: ${SIM_NAME}"

set -o pipefail
xcodebuild test \
  -project ToothBrushHero.xcodeproj \
  -scheme ToothBrushHero \
  -destination "platform=iOS Simulator,name=${SIM_NAME},OS=latest" \
  -derivedDataPath build/DerivedData \
  -resultBundlePath build/TestResults.xcresult \
  -enableCodeCoverage YES \
  CODE_SIGNING_ALLOWED=NO \
  2>&1 | tee build/xcodebuild.log
