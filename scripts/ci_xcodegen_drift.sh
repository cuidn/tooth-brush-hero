#!/usr/bin/env bash
# Fail when `xcodegen generate` changes ToothBrushHero.xcodeproj, i.e. the
# committed project is out of sync with project.yml.
#
# Uses the pinned XcodeGen release below (SHA-256 verified) so results do not
# depend on whatever version a runner has. Set ZP_XCODEGEN=/path/to/xcodegen to
# use a local binary instead (version differences may cause false drift).
# Requires macOS (the release binary is a macOS executable).
set -euo pipefail

cd "$(dirname "$0")/.."

XCODEGEN_VERSION="2.49.1"
XCODEGEN_SHA256="85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b"
XCODEGEN_URL="https://github.com/yonaskolb/XcodeGen/releases/download/${XCODEGEN_VERSION}/xcodegen.zip"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/xcodegen-drift.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

if [ -n "${ZP_XCODEGEN:-}" ]; then
  XCODEGEN="$ZP_XCODEGEN"
else
  echo "== Downloading XcodeGen ${XCODEGEN_VERSION} =="
  curl --fail --silent --show-error --location --retry 3 -o "$WORK/xcodegen.zip" "$XCODEGEN_URL"
  ACTUAL="$(shasum -a 256 "$WORK/xcodegen.zip" | awk '{print $1}')"
  if [ "$ACTUAL" != "$XCODEGEN_SHA256" ]; then
    echo "FAIL: XcodeGen checksum mismatch (expected $XCODEGEN_SHA256, got $ACTUAL)" >&2
    exit 1
  fi
  unzip -q "$WORK/xcodegen.zip" -d "$WORK"
  XCODEGEN="$WORK/xcodegen/bin/xcodegen"
fi

echo "== XcodeGen project drift =="
"$XCODEGEN" --version
"$XCODEGEN" generate --spec project.yml >/dev/null
if ! git diff --exit-code -- ToothBrushHero.xcodeproj; then
  echo "FAIL: ToothBrushHero.xcodeproj is out of sync with project.yml." >&2
  echo "Run: xcodegen generate --spec project.yml  (XcodeGen ${XCODEGEN_VERSION}) and commit the result." >&2
  exit 1
fi
echo "OK: XcodeGen project matches project.yml"
