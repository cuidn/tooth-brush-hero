#!/usr/bin/env bash
# Write the local, gitignored signing configuration for real-device builds.
#
# Usage: bash scripts/setup_local_signing.sh <APPLE_TEAM_ID>
#
# The Team ID is never printed back and Config/Local.xcconfig is never
# committed. Passing the ID on the command line is a convenience for local
# setup; avoid running this on shared machines where shell history is visible.
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: bash scripts/setup_local_signing.sh <APPLE_TEAM_ID>

Writes DEVELOPMENT_TEAM to the gitignored Config/Local.xcconfig so Xcode can
sign the app for a physical iPhone. Find the Team ID in Xcode:
Settings > Accounts > your Apple ID > team identifier (10 characters, A-Z/0-9).
USAGE
}

if [ "$#" -ne 1 ]; then
  usage >&2
  exit 2
fi

TEAM_ID="$1"
if ! [[ "$TEAM_ID" =~ ^[A-Z0-9]{10}$ ]]; then
  echo "error: Team ID must be exactly 10 characters (A-Z, 0-9)." >&2
  usage >&2
  exit 2
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

LOCAL_CONFIG="Config/Local.xcconfig"
if ! git check-ignore -q -- "$LOCAL_CONFIG" 2>/dev/null; then
  echo "error: $LOCAL_CONFIG is not gitignored; refusing to write signing settings." >&2
  exit 1
fi

umask 077
mkdir -p Config
TMP="$(mktemp Config/.Local.xcconfig.XXXXXX)"
cleanup() {
  rm -f "$TMP"
}
trap cleanup EXIT

cat > "$TMP" <<EOF
// Local signing settings. This file is gitignored; do not commit it.
// Written by scripts/setup_local_signing.sh.
DEVELOPMENT_TEAM = ${TEAM_ID}
EOF
chmod 600 "$TMP"
mv -f "$TMP" "$LOCAL_CONFIG"
trap - EXIT

echo "OK: wrote $LOCAL_CONFIG (gitignored; Team ID not shown)."
echo "Next: open ToothBrushHero.xcodeproj, select your iPhone, and press Run."
echo "See docs/development.md for device setup and troubleshooting."
