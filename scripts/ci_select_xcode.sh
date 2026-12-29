#!/usr/bin/env bash
# Select the Xcode version pinned in .xcode-version for the rest of a GitHub
# Actions job (it exports DEVELOPER_DIR through $GITHUB_ENV), so CI no longer
# depends on whichever Xcode the runner image makes the default. Fails with the
# list of installed versions when the pinned one is gone from the image.
#
# Outside GitHub Actions it prints the `export` line instead. ZP_XCODE_APPS_DIR
# overrides /Applications (used to test this script).
set -euo pipefail

cd "$(dirname "$0")/.."

version="$(tr -d '[:space:]' < .xcode-version)"
case "$version" in
  '' | *[!0-9.]*)
    echo "FAIL: .xcode-version must contain a version like 16.4, got '${version}'" >&2
    exit 1
    ;;
esac

apps_dir="${ZP_XCODE_APPS_DIR:-/Applications}"
app="${apps_dir}/Xcode_${version}.app"
if [ ! -d "$app" ]; then
  echo "FAIL: Xcode ${version} (from .xcode-version) is not installed at ${app}" >&2
  echo "Installed Xcode versions:" >&2
  ls -d "${apps_dir}"/Xcode*.app >&2 || true
  echo "Choose an installed version and update .xcode-version." >&2
  exit 1
fi

developer_dir="${app}/Contents/Developer"
if [ -n "${GITHUB_ENV:-}" ]; then
  echo "DEVELOPER_DIR=${developer_dir}" >> "$GITHUB_ENV"
else
  echo "export DEVELOPER_DIR=${developer_dir}"
fi
DEVELOPER_DIR="$developer_dir" xcodebuild -version
