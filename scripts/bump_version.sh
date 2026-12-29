#!/usr/bin/env bash
# Bump the app version in project.yml and regenerate the committed Xcode project.
#
# Usage: scripts/bump_version.sh <MAJOR.MINOR.PATCH> [build-number]
#
# Pre-1.0 rules (docs/development.md#releases-and-versioning): features bump MINOR,
# fixes bump PATCH. The build number defaults to the current one plus 1.
# It updates project.yml, the generated project and docs/requirements.md. Add the
# `## [X.Y.Z]` section to CHANGELOG.md yourself (scripts/check_build_config.py, run
# by the static checks, fails until it exists). Commit, tag (vX.Y.Z) and release by hand.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

version="${1:-}"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "usage: $0 <MAJOR.MINOR.PATCH> [build-number]" >&2
  exit 2
fi

current_build="$(sed -nE 's/^ *CURRENT_PROJECT_VERSION: "([0-9]+)".*/\1/p' project.yml)"
build="${2:-$((current_build + 1))}"
if [[ ! "$build" =~ ^[0-9]+$ ]]; then
  echo "build number must be an integer" >&2
  exit 2
fi

sed -E -i.bak \
  -e "s/^( *MARKETING_VERSION: )\"[^\"]*\"/\1\"$version\"/" \
  -e "s/^( *CURRENT_PROJECT_VERSION: )\"[^\"]*\"/\1\"$build\"/" \
  project.yml
rm -f project.yml.bak

sed -E -i.bak "s/^Version [0-9]+\.[0-9]+\.[0-9]+\./Version $version./" docs/requirements.md
rm -f docs/requirements.md.bak

if command -v xcodegen >/dev/null 2>&1; then
  xcodegen generate --spec project.yml
else
  echo "xcodegen not found: run 'xcodegen generate --spec project.yml' before committing" >&2
fi

echo "version $version (build $build). Next: update CHANGELOG.md, commit, tag v$version."
