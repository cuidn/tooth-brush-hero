#!/usr/bin/env python3
"""Static guards for project.yml (#10).

- The app version in project.yml agrees with docs/requirements.md and has a
  CHANGELOG.md section (so a bump that forgets the docs fails CI).
- The app and test targets stay in Swift 6 language mode.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def setting(text: str, key: str) -> str | None:
    match = re.search(rf'^\s*{key}:\s*"?([^"\s#]+)"?', text, re.MULTILINE)
    return match.group(1) if match else None


def main() -> int:
    project = (ROOT / "project.yml").read_text()
    errors: list[str] = []

    version = setting(project, "MARKETING_VERSION")
    if not version or not re.fullmatch(r"\d+\.\d+\.\d+", version):
        errors.append(f"project.yml: MARKETING_VERSION must be MAJOR.MINOR.PATCH, got {version!r}")
    else:
        requirements = (ROOT / "docs/requirements.md").read_text()
        if not re.search(rf"^Version {re.escape(version)}\.", requirements, re.MULTILINE):
            errors.append(f"docs/requirements.md: first line must say 'Version {version}.'")
        changelog = (ROOT / "CHANGELOG.md").read_text()
        if not re.search(rf"^## \[{re.escape(version)}\]", changelog, re.MULTILINE):
            errors.append(f"CHANGELOG.md: missing a '## [{version}]' section")

    build = setting(project, "CURRENT_PROJECT_VERSION")
    if not build or not build.isdigit():
        errors.append(f"project.yml: CURRENT_PROJECT_VERSION must be an integer, got {build!r}")

    if setting(project, "SWIFT_VERSION") != "6.0":
        errors.append("project.yml: SWIFT_VERSION must stay 6.0 (Swift 6 language mode)")
    if setting(project, "SWIFT_STRICT_CONCURRENCY") not in (None, "complete"):
        errors.append("project.yml: SWIFT_STRICT_CONCURRENCY must be complete")

    for error in errors:
        print(f"FAIL: {error}", file=sys.stderr)
    if not errors:
        print(f"OK: version {version} (build {build}) is consistent; Swift 6 mode")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
