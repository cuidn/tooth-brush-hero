#!/usr/bin/env bash
# Run the BrushCore unit tests with coverage and enforce the floor (#17).
# Used by CI (Linux). The app-logic floor is enforced on macOS by
# ci_coverage_ios.sh.
set -euo pipefail

cd "$(dirname "$0")/.."

FLOOR="${CORE_COVERAGE_FLOOR:-90}"

SWIFT_BIN_DIR="$(dirname "$(command -v swift)")"
export PATH="$SWIFT_BIN_DIR:$PATH"
if command -v llvm-cov >/dev/null 2>&1; then
  LLVM_COV="llvm-cov"
else
  echo "llvm-cov not found in PATH" >&2
  exit 1
fi

mkdir -p build
swift test --package-path BrushCore --enable-code-coverage 2>&1 | tee build/core-tests.log
TEST_COUNT="$(grep -Eo 'Executed [0-9]+ tests' build/core-tests.log | tail -1 | grep -Eo '[0-9]+' || echo unknown)"

BIN="$(find BrushCore/.build -name 'BrushCorePackageTests.xctest' -type f | head -1)"
PROF="$(find BrushCore/.build -name 'default.profdata' | head -1)"
if [ -z "$BIN" ] || [ -z "$PROF" ]; then
  echo "Coverage artifacts not found (bin=$BIN prof=$PROF)" >&2
  exit 1
fi

REPORT="$("$LLVM_COV" report "$BIN" -instr-profile="$PROF" -ignore-filename-regex='Tests|\.build')"
echo "$REPORT"
printf '%s\n' "$REPORT" | tail -1

LINE_COVERAGE="$(printf '%s\n' "$REPORT" | awk '/^TOTAL/ { print $4 }' | tr -d '%')"
if [ -z "$LINE_COVERAGE" ]; then
  echo "Could not parse the coverage total" >&2
  exit 1
fi

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### BrushCore tests and coverage"
    echo ""
    echo "- Tests: **${TEST_COUNT}** passed"
    echo "- Line coverage: **${LINE_COVERAGE}%** (floor: ${FLOOR}%)"
    echo ""
  } >> "$GITHUB_STEP_SUMMARY"
fi

awk -v cov="$LINE_COVERAGE" -v floor="$FLOOR" 'BEGIN { exit !(cov + 0 >= floor + 0) }' || {
  echo "FAIL: BrushCore line coverage ${LINE_COVERAGE}% is below the ${FLOOR}% floor" >&2
  exit 1
}
echo "OK: BrushCore line coverage ${LINE_COVERAGE}% >= ${FLOOR}%"
