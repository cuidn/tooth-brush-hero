#!/usr/bin/env bash
# Run the Clang/Swift static analyzer (`xcodebuild analyze`) for the app target
# against the iOS device SDK, unsigned, and fail on any analyzer finding or
# compiler warning (SWIFT_TREAT_WARNINGS_AS_ERRORS is also set in project.yml).
# Requires macOS with Xcode; used by the GitHub device-build job and locally.
set -euo pipefail

cd "$(dirname "$0")/.."

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "FAIL: xcodebuild not found; analysis needs macOS with Xcode." >&2
  exit 1
fi

mkdir -p build
LOG="build/analyze.log"

echo "== xcodebuild analyze (generic/platform=iOS, unsigned) =="
if ! xcodebuild analyze \
  -project ToothBrushHero.xcodeproj \
  -scheme ToothBrushHero \
  -configuration Debug \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/AnalyzeDerivedData \
  CODE_SIGNING_ALLOWED=NO \
  > "$LOG" 2>&1; then
  echo "FAIL: xcodebuild analyze failed." >&2
  grep -E "error:|warning:" "$LOG" | sort -u | head -40 >&2 || true
  exit 1
fi

# Analyzer findings are reported as warnings; fail if any appear in project sources.
grep -E "^$PWD/.*: (warning|error):" "$LOG" | sort -u > build/analyze-findings.log || true
if [ -s build/analyze-findings.log ]; then
  echo "FAIL: static analyzer reported findings:" >&2
  cat build/analyze-findings.log >&2
  exit 1
fi

echo "OK: xcodebuild analyze clean"
