#!/usr/bin/env bash
# Read the app coverage from build/TestResults.xcresult and enforce the
# app-logic floor (#17). Views and AVFoundation/UIKit/time wrappers are
# excluded on purpose: the floor measures the testable logic (AppModel, the
# observable stores and persistence/date context, SessionOrchestrator, the pure
# audio-interruption policy, SpeechLanguage, LaunchOptions parsing and
# MotionPolicy).
set -euo pipefail

cd "$(dirname "$0")/.."

RESULT="${1:-build/TestResults.xcresult}"
FLOOR="${APP_COVERAGE_FLOOR:-90}"

python3 - "$RESULT" "$FLOOR" <<'PY'
import json
import os
import subprocess
import sys

result, floor = sys.argv[1], float(sys.argv[2])

INCLUDE = [
    "ToothBrushHero/App/AppModel.swift",
    "ToothBrushHero/App/ProgressRepository.swift",
    "ToothBrushHero/App/AppDateContext.swift",
    "ToothBrushHero/App/RewardsStore.swift",
    "ToothBrushHero/App/SettingsStore.swift",
    "ToothBrushHero/App/WorkshopStore.swift",
    "ToothBrushHero/App/WardrobeStore.swift",
    "ToothBrushHero/App/SessionRecoveryStore.swift",
    "ToothBrushHero/App/SessionOrchestrator.swift",
    "ToothBrushHero/Services/AudioInterruptionPolicy.swift",
    "ToothBrushHero/Services/SpeechLanguage.swift",
    "ToothBrushHero/App/LaunchOptions.swift",
    "ToothBrushHero/App/MotionPolicy.swift",
]

if not os.path.exists(result):
    print(f"FAIL: xcresult not found: {result}", file=sys.stderr)
    sys.exit(1)

try:
    raw = subprocess.check_output(
        ["xcrun", "xccov", "view", "--report", "--json", result],
        stderr=subprocess.STDOUT,
    )
    data = json.loads(raw)
except Exception as exc:  # noqa: BLE001
    print(f"FAIL: could not read coverage from {result}: {exc}", file=sys.stderr)
    sys.exit(1)

rows = []
for target in data.get("targets", []):
    for entry in target.get("files", []):
        path = entry.get("path", "")
        for relative in INCLUDE:
            if path.endswith("/" + relative) or path == relative:
                rows.append((relative, entry))
                break

missing = [relative for relative in INCLUDE if relative not in {row[0] for row in rows}]

lines = []
lines.append("App logic coverage (Views and hardware/AVFoundation/UIKit/time wrappers excluded):")
lines.append("")
lines.append(f"{'File':<55} {'Covered':>8} {'Total':>6} {'Line %':>8}")
covered = executable = 0
for relative, entry in sorted(rows):
    c = int(entry.get("coveredLines", 0))
    e = int(entry.get("executableLines", 0))
    covered += c
    executable += e
    pct = (100.0 * c / e) if e else 0.0
    lines.append(f"{relative:<55} {c:>8} {e:>6} {pct:>7.1f}%")
if missing:
    lines.append("")
    lines.append("WARNING: no coverage data for: " + ", ".join(missing))
lines.append("")
pct = (100.0 * covered / executable) if executable else 0.0
lines.append(f"TOTAL: {covered}/{executable} lines = {pct:.1f}% (floor: {floor:.0f}%)")
report = "\n".join(lines)
print(report)

summary = os.environ.get("GITHUB_STEP_SUMMARY")
if summary:
    with open(summary, "a", encoding="utf-8") as handle:
        handle.write("### App logic coverage\n\n```\n" + report + "\n```\n\n")

if executable == 0:
    print("FAIL: no app logic coverage data found in the xcresult", file=sys.stderr)
    sys.exit(1)
if pct + 1e-9 < floor:
    print(f"FAIL: app logic coverage {pct:.1f}% is below the {floor:.0f}% floor", file=sys.stderr)
    sys.exit(1)
print(f"OK: app logic coverage {pct:.1f}% >= {floor:.0f}%")
PY
