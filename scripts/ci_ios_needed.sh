#!/usr/bin/env bash
# Decide whether the (slow, scarce) macOS iOS job must run.
#
# Reads changed file paths on stdin (one per line, e.g. from `git diff --name-only`)
# and prints `true` unless EVERY changed path is documentation-only. No input
# (unknown diff) prints `true`, so the job runs whenever we cannot be sure.
#
# Documentation-only: *.md, docs/**, LICENSE, .github/ISSUE_TEMPLATE/**,
# .github/pull_request_template.md, .github/CODEOWNERS.
# Everything else (sources, project.yml, scripts, workflows, assets) needs iOS.
set -euo pipefail

seen=0
while IFS= read -r path; do
  [ -z "$path" ] && continue
  seen=1
  case "$path" in
    *.md | docs/* | LICENSE | .github/ISSUE_TEMPLATE/* | .github/CODEOWNERS) ;;
    *)
      echo true
      exit 0
      ;;
  esac
done

if [ "$seen" -eq 0 ]; then
  echo true
else
  echo false
fi
