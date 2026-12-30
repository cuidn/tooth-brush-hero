#!/usr/bin/env bash
# Report a failed nightly (scheduled) CI run as a GitHub issue, so the failure
# shows up in the issue list that people and agents work from instead of only
# in an email. At most one issue is open at a time: the first failure opens it,
# later failures comment on it, and the maintainer closes it once fixed.
#
# Needs: GH_TOKEN with `issues: write`, GH_REPO (owner/name) and RUN_URL (the
# failed workflow run). Used by the `nightly-alert` job in ci.yml.
set -euo pipefail

: "${GH_REPO:?GH_REPO is required}"
: "${RUN_URL:?RUN_URL is required}"

LABEL="nightly-failure"
TITLE="[CI] Nightly full-tier run failed"

# Create the label on first use; an existing label is fine.
gh label create "$LABEL" --color B60205 \
  --description "The scheduled full-tier CI run failed" >/dev/null 2>&1 || true

existing="$(gh issue list --state open --label "$LABEL" --limit 1 \
  --json number --jq '.[0].number // empty')"

body="The scheduled full-tier CI run on \`main\` failed: ${RUN_URL}

Open the run, find the failing job and fix the cause (a flaky test gets a root-cause fix or a
quarantine with an issue, never a blind re-run; see docs/testing.md). Close this issue once the
nightly run is green again."

if [ -n "$existing" ]; then
  gh issue comment "$existing" --body "Failed again: ${RUN_URL}"
  echo "Commented on issue #${existing}"
else
  gh issue create --title "$TITLE" --label "$LABEL" --label ci --body "$body"
fi
