#!/usr/bin/env bash
# Generate the documentation screenshots with the opt-in ScreenshotUITests and
# export them from the xcresult as JPEGs into build/screenshots/<language>/.
# Nothing is committed: copy the files you want into docs/screenshots/ by hand.
#
# Usage: bash scripts/ci_screenshots.sh [de|en|zh-Hans]   (default: de)
# Requires macOS with Xcode and an iPhone simulator.
set -euo pipefail

cd "$(dirname "$0")/.."

LANGUAGE="${1:-de}"
case "$LANGUAGE" in
  de | en | zh-Hans) ;;
  *)
    echo "Unsupported language '$LANGUAGE' (use de, en or zh-Hans)" >&2
    exit 2
    ;;
esac

OUT="build/screenshots/$LANGUAGE"
RESULT="build/Screenshots-$LANGUAGE.xcresult"
rm -rf "$OUT" "$RESULT" "build/screenshot-attachments"
mkdir -p "$OUT" build

SIM_NAME="${ZP_SCREENSHOT_DEVICE:-}"
[ -n "$SIM_NAME" ] || SIM_NAME="$(xcrun simctl list devices available -j | python3 -c '
import json, sys
names = sorted({d["name"] for runtime, devices in json.load(sys.stdin)["devices"].items()
                if "iOS" in runtime for d in devices if d["name"].startswith("iPhone")})
preferred = ["iPhone 16 Pro", "iPhone 16", "iPhone 17 Pro", "iPhone 15 Pro", "iPhone 15"]
print(next((n for n in preferred if n in names), names[0] if names else "iPhone 16 Pro"))
')"
echo "Simulator: $SIM_NAME, language: $LANGUAGE"

TEST_RUNNER_ZP_SCREENSHOT_RUN=1 TEST_RUNNER_ZP_SCREENSHOT_LANGUAGE="$LANGUAGE" \
  xcodebuild test \
  -project ToothBrushHero.xcodeproj \
  -scheme ToothBrushHero \
  -destination "platform=iOS Simulator,name=${SIM_NAME},OS=latest" \
  -derivedDataPath build/DerivedData \
  -resultBundlePath "$RESULT" \
  "-only-testing:ToothBrushHeroUITests/ScreenshotUITests${ZP_SCREENSHOT_ONLY:+/$ZP_SCREENSHOT_ONLY}" \
  CODE_SIGNING_ALLOWED=NO \
  > "build/screenshots-$LANGUAGE.log" 2>&1 || {
  echo "FAIL: screenshot UI test failed; see build/screenshots-$LANGUAGE.log" >&2
  tail -30 "build/screenshots-$LANGUAGE.log" >&2
  exit 1
}

xcrun xcresulttool export attachments --path "$RESULT" --output-path build/screenshot-attachments >/dev/null

python3 - "$OUT" <<'PY'
import json
import subprocess
import sys
from pathlib import Path

out = Path(sys.argv[1])
root = Path("build/screenshot-attachments")
manifest = json.loads((root / "manifest.json").read_text())
count = 0
for test in manifest:
    for attachment in test.get("attachments", []):
        name = attachment["suggestedHumanReadableName"].split("_")[0]
        source = root / attachment["exportedFileName"]
        target = out / f"{name}.jpg"
        subprocess.run(
            ["sips", "-s", "format", "jpeg", "-s", "formatOptions", "85", str(source), "--out", str(target)],
            check=True,
            stdout=subprocess.DEVNULL,
        )
        count += 1
if count == 0:
    sys.exit("FAIL: no screenshots were attached")
print(f"OK: exported {count} screenshots to {out}")
PY
ls -1 "$OUT"
