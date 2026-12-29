#!/usr/bin/env bash
# Lint all Swift sources with swift-format in strict mode (config: .swift-format).
# Run scripts/format.sh to fix formatting issues automatically.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=scripts/swift_format_common.sh
source scripts/swift_format_common.sh
if run_swift_format lint --recursive --strict "${SWIFT_FORMAT_PATHS[@]}"; then
  echo "OK: swift-format lint clean"
else
  echo "FAIL: swift-format lint found issues (run scripts/format.sh)" >&2
  exit 1
fi
