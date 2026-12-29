#!/usr/bin/env bash
# Local CI pipeline (Linux-friendly) to verify the repo without GitHub-hosted
# runners. Stages:
#   core   - BrushCore tests + coverage (local Swift or pinned Swift container
#            on a remote Docker host)
#   static - Swift parse, shell -n, XcodeGen drift, privacy manifest and
#            DEBUG-only test-hook checks
#   mac    - optional: rsync to a macOS host and run the iOS build/unit/UI
#            tests, app coverage, Release checks and the real-device SDK build/
#            signing checks over SSH; skipped when no macOS host is configured
#            or reachable.
#
# Reports are written to build/local-ci/<UTC timestamp>/ (with a `latest`
# symlink to the newest run).
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 1

CORE_REMOTE="${ZP_CORE_REMOTE:-}"
MAC_HOST="${ZP_MAC_HOST:-}"
MAC_DIR="${ZP_MAC_DIR:-toothbrushhero-ci}"
MAC_REQUIRED=0
RUN_CORE=1
RUN_STATIC=1
RUN_MAC=1
SWIFT_IMAGE="swift:6.2-noble@sha256:0c3cb5ee1d26d362bed002529027e9eda5389bd67319a2bb0734ede78be6e122"

usage() {
  cat <<'USAGE'
Usage: bash scripts/ci_local.sh [options]

Options:
  --core-remote HOST    Run BrushCore tests in the pinned swift:6.2-noble
                        container via Docker on HOST (e.g. a Docker host).
                        Default: run with the local Swift toolchain.
  --mac-host HOST       macOS host (SSH) for the iOS build/test/coverage/
                        release stages. Also read from ZP_MAC_HOST.
  --require-mac         Fail when the macOS stage is skipped/unreachable.
  --skip-core           Skip the BrushCore stage.
  --skip-static         Skip the static checks stage.
  --skip-mac            Do not attempt the macOS stage.
  -h, --help            Show this help.

Environment:
  ZP_CORE_REMOTE, ZP_MAC_HOST, ZP_MAC_DIR (default toothbrushhero-ci)

Notes:
  - Linux cannot compile SwiftUI/UIKit or run the iOS Simulator. The mac
    stage needs an awake Mac with Xcode; this pipeline reports it as SKIP
    otherwise (unless --require-mac is given).
  - BrushCore tests need Swift 6.2; the script tries the known local
    toolchain path ($HOME/.local/swift-6.2-RELEASE-ubuntu24.04/usr/bin).
USAGE
}

while [ $# -gt 0 ]; do
  case "$1" in
    --core-remote) CORE_REMOTE="${2:-}"; shift 2 ;;
    --core-remote=*) CORE_REMOTE="${1#*=}"; shift ;;
    --mac-host) MAC_HOST="${2:-}"; shift 2 ;;
    --mac-host=*) MAC_HOST="${1#*=}"; shift ;;
    --require-mac) MAC_REQUIRED=1; shift ;;
    --skip-core) RUN_CORE=0; shift ;;
    --skip-static) RUN_STATIC=0; shift ;;
    --skip-mac) RUN_MAC=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [ "$MAC_REQUIRED" -eq 1 ] && [ -z "$MAC_HOST" ]; then
  echo "--require-mac needs --mac-host or ZP_MAC_HOST" >&2
  exit 2
fi

if ! command -v swift >/dev/null 2>&1; then
  for candidate in \
    "$HOME/.local/swift-6.2-RELEASE-ubuntu24.04/usr/bin" \
    "$HOME/.local/swift/usr/bin" \
    /usr/local/swift/usr/bin; do
    if [ -x "$candidate/swift" ]; then
      export PATH="$candidate:$PATH"
      break
    fi
  done
fi

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
REPORT="$ROOT/build/local-ci/$STAMP"
mkdir -p "$REPORT"
ln -sfn "$STAMP" "$ROOT/build/local-ci/latest"

STAGE_ROWS=()
OVERALL=0

record() {
  # record <name> <status> <duration> <log-or-reason>
  STAGE_ROWS+=("| $1 | $2 | $3 | $4 |")
}

run_stage() {
  local name="$1"; shift
  local log="$REPORT/$name.log"
  local start=$SECONDS
  echo ""
  echo "=== [$name] ==="
  ( "$@" ) 2>&1 | tee "$log"
  local code=${PIPESTATUS[0]}
  local duration="$((SECONDS - start))s"
  if [ "$code" -eq 0 ]; then
    record "$name" "PASS" "$duration" "\`$log\`"
    echo ">>> $name: PASS ($duration)"
  else
    record "$name" "FAIL" "$duration" "\`$log\`"
    echo ">>> $name: FAIL ($duration)"
    OVERALL=1
  fi
  return "$code"
}

skip_stage() {
  local name="$1" reason="$2"
  record "$name" "SKIP" "-" "$reason"
  echo ""
  echo "=== [$name] SKIPPED: $reason ==="
}

# Runs the BrushCore job inside the pinned Swift container on a remote Docker
# host. The working tree is tarred over SSH and deleted afterwards.
run_core_remote() {
  local host="$1"
  if ! ssh -o BatchMode=yes -o ConnectTimeout=8 "$host" true; then
    echo "Cannot reach Docker host '$host' via SSH" >&2
    return 1
  fi
  if ! ssh -o BatchMode=yes "$host" 'command -v docker >/dev/null 2>&1'; then
    echo "Docker is not available on '$host'" >&2
    return 1
  fi
  if ! ssh -o BatchMode=yes "$host" "docker image inspect '$SWIFT_IMAGE' >/dev/null 2>&1"; then
    echo "Pulling $SWIFT_IMAGE on $host (one-time) ..."
    ssh -o BatchMode=yes "$host" "docker pull '$SWIFT_IMAGE'" || return 1
  fi
  local remote_dir
  remote_dir="$(ssh -o BatchMode=yes "$host" 'mktemp -d /tmp/toothbrushhero-ci.XXXXXX')" || return 1
  local cleanup=1
  tar --exclude='./.git' --exclude='./build' --exclude='./BrushCore/.build' --exclude='./.build' \
    -cf - . | ssh -o BatchMode=yes "$host" "tar -xf - -C '$remote_dir'" || cleanup=0
  local code=1
  if [ "$cleanup" -eq 1 ]; then
    ssh -o BatchMode=yes "$host" \
      "docker run --rm -v '$remote_dir:/work' -w /work '$SWIFT_IMAGE' bash scripts/ci_coverage_core.sh"
    code=$?
  fi
  ssh -o BatchMode=yes "$host" "rm -rf '$remote_dir'" >/dev/null 2>&1 || true
  return "$code"
}

run_core() {
  if [ -n "$CORE_REMOTE" ]; then
    echo "Running BrushCore tests in $SWIFT_IMAGE on $CORE_REMOTE"
    run_core_remote "$CORE_REMOTE"
  else
    echo "Running BrushCore tests with the local Swift toolchain"
    bash scripts/ci_coverage_core.sh
  fi
}

# Syncs the working tree to a macOS host and runs the same scripts as the
# GitHub ios-tests and device-build jobs. Returns non-zero on the first failing
# stage. Config/Local.xcconfig is excluded so a local Team ID is never copied
# to the macOS host; ci_device_checks.sh writes and removes its own dummy file.
run_mac_stage() {
  local host="$1"
  echo "Syncing working tree to $host:$MAC_DIR"
  ssh -o BatchMode=yes "$host" "mkdir -p '$MAC_DIR'" || return 1
  rsync -az --delete \
    --exclude '.git' --exclude 'build' --exclude 'BrushCore/.build' --exclude '.build' \
    --exclude 'Config/Local.xcconfig' \
    "$ROOT/" "$host:$MAC_DIR/" || return 1

  local mac_log="$REPORT/mac.log"
  : > "$mac_log"
  local stage
  for stage in ios-test coverage-ios release-checks device-checks analyze xcodegen-drift; do
    local cmd
    case "$stage" in
      ios-test)
        cmd="xcodebuild -version && bash scripts/ci_ios_test.sh" ;;
      coverage-ios)
        cmd="bash scripts/ci_coverage_ios.sh" ;;
      release-checks)
        cmd="bash scripts/ci_release_checks.sh" ;;
      device-checks)
        cmd="bash scripts/ci_device_checks.sh" ;;
      analyze)
        cmd="bash scripts/ci_analyze.sh" ;;
      xcodegen-drift)
        cmd="bash scripts/ci_xcodegen_drift.sh" ;;
    esac
    echo ""
    echo "--- macOS stage: $stage ---"
    if ! ssh -o BatchMode=yes "$host" "cd '$MAC_DIR' && $cmd" 2>&1 | tee -a "$mac_log"; then
      echo "macOS stage failed: $stage" >&2
      return 1
    fi
  done

  # Fetch logs/artifacts for local inspection (best effort).
  rsync -az "$host:$MAC_DIR/build/xcodebuild.log" "$REPORT/xcodebuild.log" 2>/dev/null || true
  rsync -az "$host:$MAC_DIR/build/TestResults.xcresult" "$REPORT/" 2>/dev/null || true
  rsync -az "$host:$MAC_DIR/build/device-settings.log" "$REPORT/device-settings.log" 2>/dev/null || true
  rsync -az "$host:$MAC_DIR/build/device-build.log" "$REPORT/device-build.log" 2>/dev/null || true
  return 0
}

echo "Local CI starting"
echo "  host:    $(hostname)"
echo "  repo:    $ROOT"
echo "  commit:  $(git rev-parse --short HEAD 2>/dev/null || echo unknown) $(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo '')"
DIRTY="$(git status --porcelain 2>/dev/null | wc -l | tr -d ' ')"
echo "  dirty:   $DIRTY file(s)"
echo "  report:  $REPORT"

if [ "$RUN_CORE" -eq 1 ]; then
  run_stage core run_core || true
else
  skip_stage core "disabled with --skip-core"
fi

if [ "$RUN_STATIC" -eq 1 ]; then
  run_stage static bash scripts/ci_static_checks.sh || true
else
  skip_stage static "disabled with --skip-static"
fi

if [ "$RUN_MAC" -eq 0 ]; then
  skip_stage mac "disabled with --skip-mac"
elif [ -z "$MAC_HOST" ]; then
  skip_stage mac "no macOS host configured (use --mac-host or ZP_MAC_HOST); Linux cannot run iOS builds/UI tests"
elif ! ssh -o BatchMode=yes -o ConnectTimeout=8 "$MAC_HOST" true 2>/dev/null; then
  if [ "$MAC_REQUIRED" -eq 1 ]; then
    record mac "FAIL" "-" "unreachable: $MAC_HOST"
    OVERALL=1
    echo ""
    echo "=== [mac] FAIL: cannot reach $MAC_HOST via SSH ==="
  else
    skip_stage mac "host $MAC_HOST is unreachable (offline/asleep); iOS stage skipped"
  fi
else
  run_stage mac run_mac_stage "$MAC_HOST" || true
fi

# ---- summary -------------------------------------------------------------
CORE_COVERAGE="$(grep -hE 'OK: BrushCore line coverage' "$REPORT/core.log" 2>/dev/null | tail -1 | cut -c1-160 || true)"
APP_COVERAGE="$(grep -hE 'TOTAL: .*floor' "$REPORT/mac.log" 2>/dev/null | tail -1 | cut -c1-160 || true)"
CORE_TESTS="$(grep -hE 'Executed [0-9]+ tests' "$REPORT/core.log" 2>/dev/null | tail -1 | sed -E 's/^[[:space:]]+//' | cut -c1-100 || true)"
APP_TESTS="$(grep -hE 'Executed [0-9]+ tests' "$REPORT/mac.log" 2>/dev/null | tail -1 | sed -E 's/^[[:space:]]+//' | cut -c1-100 || true)"

SUMMARY="$REPORT/summary.md"
{
  echo "# Local CI report"
  echo ""
  echo "- Started: $STAMP UTC"
  echo "- Host: $(hostname)"
  echo "- Commit: $(git rev-parse --short HEAD 2>/dev/null || echo unknown) ($(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo ''))"
  echo "- Working tree: $DIRTY uncommitted file(s)"
  echo ""
  echo "| Stage | Status | Duration | Log / reason |"
  echo "| --- | --- | --- | --- |"
  printf '%s\n' "${STAGE_ROWS[@]}"
  echo ""
  if [ -n "$CORE_TESTS" ] || [ -n "$CORE_COVERAGE" ]; then
    echo "## BrushCore"
    echo ""
    [ -n "$CORE_TESTS" ] && echo "- $CORE_TESTS"
    [ -n "$CORE_COVERAGE" ] && echo "- $CORE_COVERAGE"
    echo ""
  fi
  if [ -n "$APP_TESTS" ] || [ -n "$APP_COVERAGE" ]; then
    echo "## iOS / app"
    echo ""
    [ -n "$APP_TESTS" ] && echo "- $APP_TESTS"
    [ -n "$APP_COVERAGE" ] && echo "- $APP_COVERAGE"
    echo ""
  fi
} > "$SUMMARY"

echo ""
echo "================ LOCAL CI SUMMARY ================"
cat "$SUMMARY"
echo "=================================================="
echo "Full logs: $REPORT"
echo "Report:    $SUMMARY"

if [ "$OVERALL" -ne 0 ]; then
  echo "LOCAL CI: FAIL"
  exit 1
fi
echo "LOCAL CI: PASS"
