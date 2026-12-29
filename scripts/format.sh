#!/usr/bin/env bash
# Format all Swift sources in place with swift-format (config: .swift-format).
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=scripts/swift_format_common.sh
source scripts/swift_format_common.sh
run_swift_format format --in-place --recursive "${SWIFT_FORMAT_PATHS[@]}"
echo "OK: Swift sources formatted"
