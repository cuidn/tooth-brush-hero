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

# Resolve the UDID of that model on the newest installed iOS runtime so the
# build/test commands and the boot step address exactly one device.
SIM_UDID="$(SIM_NAME="$SIM_NAME" python3 - <<'PY'
import json, os, subprocess

data = json.loads(
    subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"])
)
name = os.environ["SIM_NAME"]


def runtime_key(runtime):
    # com.apple.CoreSimulator.SimRuntime.iOS-18-5 -> (18, 5)
    parts = runtime.rsplit("iOS-", 1)[-1].split("-")
    return tuple(int(part) for part in parts if part.isdigit())


candidates = []
for runtime, devices in data.get("devices", {}).items():
    if "iOS" not in runtime:
        continue
    for device in devices:
        if device["name"] == name and device.get("isAvailable", True):
            candidates.append((runtime_key(runtime), device["udid"]))
print(max(candidates)[1] if candidates else "")
PY
)"
SIM_UDID="$(printf '%s' "$SIM_UDID" | tr -d '\r\n')"
if [ -z "$SIM_UDID" ]; then
  echo "FAIL: could not resolve a simulator UDID for ${SIM_NAME}" >&2
  exit 1
fi
echo "Simulator UDID: ${SIM_UDID}"

# Test tier (#12 follow-up). `full` (default, also used locally) runs every unit
# and UI test. `fast` runs all unit tests plus the UI smoke list in
# scripts/ui_smoke_tests.txt; CI uses it for pushes to main.
TIER="${ZP_TEST_TIER:-full}"
ONLY_TESTING_ARGS=()
case "$TIER" in
  full) ;;
  fast)
    ONLY_TESTING_ARGS+=("-only-testing:ToothBrushHeroTests")
    while IFS= read -r line; do
      line="${line%%#*}"
      line="$(printf '%s' "$line" | tr -d '[:space:]')"
      if [ -n "$line" ]; then
        ONLY_TESTING_ARGS+=("-only-testing:ToothBrushHeroUITests/${line}")
      fi
    done < scripts/ui_smoke_tests.txt
    ;;
  *)
    echo "FAIL: ZP_TEST_TIER must be 'fast' or 'full', got '${TIER}'" >&2
    exit 2
    ;;
esac
echo "Test tier: ${TIER}"

TIMINGS="build/ci-timings.txt"
: > "$TIMINGS"
record_phase() { echo "$1 $((SECONDS - $2))" >> "$TIMINGS"; }

set -o pipefail

# Phase 1: boot the simulator on its own so the time is visible (about 100 s
# cold on a hosted runner). Overlapping it with the checks or the build was
# tried and did not help on the 3-core runner (docs/testing.md).
phase_start=$SECONDS
xcrun simctl bootstatus "$SIM_UDID" -b
record_phase "simulator-boot" "$phase_start"

XCODEBUILD_ARGS=(
  -project ToothBrushHero.xcodeproj
  -scheme ToothBrushHero
  -destination "platform=iOS Simulator,id=${SIM_UDID}"
  -derivedDataPath build/DerivedData
  -enableCodeCoverage YES
  CODE_SIGNING_ALLOWED=NO
)

# Phase 2: compile app + test bundles.
phase_start=$SECONDS
xcodebuild build-for-testing "${XCODEBUILD_ARGS[@]}" 2>&1 | tee build/xcodebuild.log
record_phase "build-for-testing" "$phase_start"

# Phase 3: run unit + UI tests.
phase_start=$SECONDS
# `${arr[@]+...}`: an empty array must not trip `set -u` on macOS bash 3.2.
xcodebuild test-without-building "${XCODEBUILD_ARGS[@]}" \
  ${ONLY_TESTING_ARGS[@]+"${ONLY_TESTING_ARGS[@]}"} \
  -resultBundlePath build/TestResults.xcresult \
  2>&1 | tee -a build/xcodebuild.log
record_phase "tests" "$phase_start"

echo "== Phase timings (s) =="
cat "$TIMINGS"

# Job summary: test counts and phase timings (coverage is appended by
# ci_coverage_ios.sh). Only written on GitHub Actions.
python3 scripts/ci_test_summary.py build/TestResults.xcresult "$TIMINGS" || true
