#!/usr/bin/env bash
# Build the app and run the UI smoke tests on an available iPhone simulator.
# Used by GitHub Actions (macos-15 runner) and usable locally on a Mac.
# Usage: bash scripts/ci_ios_test.sh [--boot-only]
#   --boot-only  select the simulator and start booting it, then exit. CI runs
#                this first so the ~100 s cold boot overlaps other work.
set -euo pipefail

cd "$(dirname "$0")/.."

BOOT_ONLY=0
if [ "${1:-}" = "--boot-only" ]; then
  BOOT_ONLY=1
fi

mkdir -p build
if [ "$BOOT_ONLY" -eq 0 ]; then
  rm -rf build/TestResults.xcresult
fi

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

# `simctl boot` returns immediately on a developer Mac but blocks until the
# device is booted on hosted runners (~70-100 s), so run it in the background.
# It exits non-zero when the device is already booting or booted, which is fine;
# `simctl bootstatus -b` below waits for readiness either way.
nohup xcrun simctl boot "$SIM_UDID" >/dev/null 2>&1 &
disown || true
if [ "$BOOT_ONLY" -eq 1 ]; then
  echo "Simulator boot started."
  exit 0
fi

TIMINGS="build/ci-timings.txt"
: > "$TIMINGS"
record_phase() { echo "$1 $((SECONDS - $2))" >> "$TIMINGS"; }

set -o pipefail

XCODEBUILD_ARGS=(
  -project ToothBrushHero.xcodeproj
  -scheme ToothBrushHero
  -destination "platform=iOS Simulator,id=${SIM_UDID}"
  -derivedDataPath build/DerivedData
  -enableCodeCoverage YES
  CODE_SIGNING_ALLOWED=NO
)

# Phase 1: compile app + test bundles (the simulator keeps booting meanwhile).
phase_start=$SECONDS
xcodebuild build-for-testing "${XCODEBUILD_ARGS[@]}" 2>&1 | tee build/xcodebuild.log
record_phase "build-for-testing" "$phase_start"

# Phase 2: wait for the simulator (booting since the start of the script or of
# the CI job), then run unit + UI tests. "simulator-wait" is only the part of
# the boot that was not hidden behind the build.
phase_start=$SECONDS
xcrun simctl bootstatus "$SIM_UDID" -b
record_phase "simulator-wait" "$phase_start"

phase_start=$SECONDS
xcodebuild test-without-building "${XCODEBUILD_ARGS[@]}" \
  -resultBundlePath build/TestResults.xcresult \
  2>&1 | tee -a build/xcodebuild.log
record_phase "tests" "$phase_start"

echo "== Phase timings (s) =="
cat "$TIMINGS"

# Job summary: test counts and phase timings (coverage is appended by
# ci_coverage_ios.sh). Only written on GitHub Actions.
python3 scripts/ci_test_summary.py build/TestResults.xcresult "$TIMINGS" || true
