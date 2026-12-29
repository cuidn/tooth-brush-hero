#!/usr/bin/env bash
# Static checks that do not need macOS/VoiceOver/Xcode. Used by ci_local.sh
# so the repo can be verified without GitHub-hosted runners.
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"
FAIL=0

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

echo "== Swift syntax parse (app + app tests + UI tests) =="
if ! command -v swiftc >/dev/null 2>&1; then
  echo "SKIP: swiftc not found (Swift syntax parse skipped; the iOS job compiles the app)"
else
  PARSE_FAIL=0
  ERR_FILE="$(mktemp)"
  trap 'rm -f "$ERR_FILE"' EXIT
  while IFS= read -r file; do
    if ! swiftc -parse "$file" 2>"$ERR_FILE"; then
      echo "PARSE FAIL: $file" >&2
      head -20 "$ERR_FILE" >&2
      PARSE_FAIL=1
    fi
  done < <(find ToothBrushHero ToothBrushHeroTests ToothBrushHeroUITests -name '*.swift' | sort)
  if [ "$PARSE_FAIL" -ne 0 ]; then
    echo "FAIL: Swift parse errors" >&2
    FAIL=1
  else
    echo "OK: all Swift files parse"
  fi
fi

echo "== swift-format lint =="
if command -v swift-format >/dev/null 2>&1 || swift format --version >/dev/null 2>&1 \
  || xcrun --find swift-format >/dev/null 2>&1; then
  if ! bash scripts/lint.sh; then
    FAIL=1
  fi
else
  echo "SKIP: swift-format not found (CI lints inside the pinned Swift container)"
fi

echo "== Localization catalog =="
if ! python3 scripts/check_localization.py; then
  FAIL=1
fi

echo "== Shell script syntax =="
SH_FAIL=0
for script in scripts/*.sh; do
  if ! bash -n "$script"; then
    echo "FAIL: bash -n $script" >&2
    SH_FAIL=1
  fi
done
if [ "$SH_FAIL" -ne 0 ]; then FAIL=1; else echo "OK: shell scripts parse"; fi

echo "== ShellCheck =="
if command -v shellcheck >/dev/null 2>&1; then
  if shellcheck scripts/*.sh; then
    echo "OK: ShellCheck clean"
  else
    echo "FAIL: ShellCheck found issues" >&2
    FAIL=1
  fi
elif [ "${ZP_REQUIRE_TOOLS:-0}" = "1" ]; then
  echo "FAIL: shellcheck not found (ZP_REQUIRE_TOOLS=1)" >&2
  FAIL=1
else
  echo "SKIP: shellcheck not found (brew/apt install shellcheck)"
fi

echo "== Python scripts compile =="
PYC_DIR="$(mktemp -d)"
PYC_FAIL=0
for script in scripts/*.py; do
  if ! python3 - "$script" "$PYC_DIR/out.pyc" <<'PY'
import py_compile, sys
py_compile.compile(sys.argv[1], cfile=sys.argv[2], doraise=True)
PY
  then
    echo "FAIL: py_compile $script" >&2
    PYC_FAIL=1
  fi
done
rm -rf "$PYC_DIR"
if [ "$PYC_FAIL" -ne 0 ]; then FAIL=1; else echo "OK: Python scripts compile"; fi

echo "== Build config (version sync, Swift 6 mode) =="
if ! python3 scripts/check_build_config.py; then
  FAIL=1
fi

echo "== Fast-tier UI smoke list =="
if ! python3 scripts/check_ui_smoke_tests.py; then
  FAIL=1
fi

echo "== Required docs and Markdown links =="
if ! python3 scripts/check_docs.py; then
  FAIL=1
fi

echo "== XcodeGen project drift (local, if xcodegen is installed) =="
XCODEGEN="$(command -v xcodegen || true)"
if [ -z "$XCODEGEN" ] && [ -x "$HOME/.local/src/XcodeGen/.build/release/xcodegen" ]; then
  XCODEGEN="$HOME/.local/src/XcodeGen/.build/release/xcodegen"
fi
if [ -z "$XCODEGEN" ]; then
  echo "SKIP: xcodegen not found (project drift not checked)"
else
  TMP="$(mktemp -d)"
  rsync -a \
    --exclude '.git' --exclude 'build' --exclude 'BrushCore/.build' --exclude '.build' \
    "$ROOT/" "$TMP/"
  ( cd "$TMP" && "$XCODEGEN" generate --spec project.yml >/dev/null )
  if diff -rq "$ROOT/ToothBrushHero.xcodeproj" "$TMP/ToothBrushHero.xcodeproj" > "$TMP/drift.txt"; then
    echo "OK: XcodeGen project matches project.yml"
  else
    echo "FAIL: ToothBrushHero.xcodeproj is out of sync with project.yml" >&2
    head -30 "$TMP/drift.txt" >&2
    echo "Run: xcodegen generate --spec project.yml" >&2
    FAIL=1
  fi
  rm -rf "$TMP"
fi

echo "== Local signing config isolation =="
SIGN_FAIL=0
if ! grep -qx 'Config/Local.xcconfig' .gitignore; then
  echo "FAIL: .gitignore does not ignore Config/Local.xcconfig" >&2
  SIGN_FAIL=1
fi
if grep -qE 'DEVELOPMENT_TEAM[[:space:]]*=[[:space:]]*[A-Za-z0-9]' ToothBrushHero.xcodeproj/project.pbxproj; then
  echo "FAIL: project.pbxproj contains a DEVELOPMENT_TEAM value" >&2
  SIGN_FAIL=1
fi
if grep -qE '^[[:space:]]*DEVELOPMENT_TEAM:[[:space:]]*[^[:space:]#]' project.yml; then
  echo "FAIL: project.yml contains a DEVELOPMENT_TEAM value" >&2
  SIGN_FAIL=1
fi
if grep -q 'Shared.xcconfig' project.yml && [ -f Config/Shared.xcconfig ] && grep -q 'Local.xcconfig' Config/Shared.xcconfig; then
  echo "OK: signing Team ID stays in gitignored Config/Local.xcconfig"
else
  echo "FAIL: Shared.xcconfig local include is missing" >&2
  SIGN_FAIL=1
fi
if [ "$SIGN_FAIL" -ne 0 ]; then FAIL=1; fi

echo "== Privacy manifest (static) =="
if ! python3 - <<'PY'
import plistlib, sys
path = 'ToothBrushHero/PrivacyInfo.xcprivacy'
try:
    with open(path, 'rb') as handle:
        data = plistlib.load(handle)
except Exception as exc:
    print(f'FAIL: cannot parse {path}: {exc}', file=sys.stderr)
    sys.exit(1)
errors = []
if data.get('NSPrivacyTracking') is not False:
    errors.append('NSPrivacyTracking must be false')
if data.get('NSPrivacyTrackingDomains', []) != []:
    errors.append('NSPrivacyTrackingDomains must be empty')
if data.get('NSPrivacyCollectedDataTypes', []) != []:
    errors.append('NSPrivacyCollectedDataTypes must be empty')
apis = {
    entry.get('NSPrivacyAccessedAPIType'): entry.get('NSPrivacyAccessedAPITypeReasons', [])
    for entry in data.get('NSPrivacyAccessedAPITypes', [])
}
if 'NSPrivacyAccessedAPICategoryUserDefaults' not in apis:
    errors.append('missing UserDefaults accessed-API declaration')
elif 'CA92.1' not in apis['NSPrivacyAccessedAPICategoryUserDefaults']:
    errors.append('UserDefaults missing reason CA92.1')
if errors:
    print('FAIL: ' + '; '.join(errors), file=sys.stderr)
    sys.exit(1)
print('OK: PrivacyInfo.xcprivacy declares UserDefaults/CA92.1 and no tracking/data collection')
PY
then
  FAIL=1
fi

echo "== Release test-hook isolation (static) =="
if ! python3 - <<'PY'
from pathlib import Path
import sys

violations = []
found_debug_only = False
for path in sorted(Path('ToothBrushHero').rglob('*.swift')):
    text = path.read_text(encoding='utf-8')
    if 'ZP_UI_TEST_' not in text:
        continue
    debug_stack = []
    for lineno, line in enumerate(text.splitlines(), 1):
        stripped = line.strip()
        # Documentation comments mention the variable names on purpose; only
        # executable code counts for the isolation check.
        if stripped.startswith('//') or stripped.startswith('*') or stripped.startswith('/*'):
            continue
        if stripped.startswith('#if DEBUG'):
            debug_stack.append(True)
            continue
        if stripped.startswith('#else') and debug_stack:
            debug_stack[-1] = False
            continue
        if stripped.startswith('#endif') and debug_stack:
            debug_stack.pop()
            continue
        if 'ZP_UI_TEST_' in line:
            if path.name != 'LaunchOptions.swift':
                violations.append(f'{path}:{lineno}: ZP_UI_TEST_ outside LaunchOptions.swift')
            elif not debug_stack or not debug_stack[-1]:
                violations.append(f'{path}:{lineno}: ZP_UI_TEST_ outside #if DEBUG')
            else:
                found_debug_only = True

if violations:
    print('FAIL: ' + '; '.join(violations), file=sys.stderr)
    sys.exit(1)
if not found_debug_only:
    print('FAIL: expected DEBUG-only ZP_UI_TEST_ parsing in LaunchOptions.swift', file=sys.stderr)
    sys.exit(1)
print('OK: ZP_UI_TEST_ is only parsed inside #if DEBUG in LaunchOptions.swift')
PY
then
  FAIL=1
fi

echo "== Release-check script references =="
if ! grep -q 'PrivacyInfo.xcprivacy' scripts/ci_release_checks.sh; then
  echo "FAIL: ci_release_checks.sh does not check the bundled privacy manifest" >&2
  FAIL=1
fi
if ! grep -q 'ZP_UI_TEST_' scripts/ci_release_checks.sh; then
  echo "FAIL: ci_release_checks.sh does not check the Release binary for test hooks" >&2
  FAIL=1
fi
if [ "$FAIL" -eq 0 ]; then
  echo "OK: scripts/ci_release_checks.sh covers privacy manifest and ZP_UI_TEST_ hooks"
fi

if [ "$FAIL" -ne 0 ]; then
  echo "STATIC CHECKS: FAIL" >&2
  exit 1
fi
echo "STATIC CHECKS: PASS"
