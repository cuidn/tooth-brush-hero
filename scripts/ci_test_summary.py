#!/usr/bin/env python3
"""Append iOS test counts and phase timings to the GitHub job summary.

Usage: ci_test_summary.py <xcresult> <timings-file>

The timings file has one "<phase> <seconds>" pair per line. When
GITHUB_STEP_SUMMARY is not set (local runs) the markdown is printed instead.
Never fails the build: a missing summary must not hide test results.
"""
import json
import os
import subprocess
import sys


def test_counts(result):
    raw = subprocess.check_output(
        ["xcrun", "xcresulttool", "get", "test-results", "summary", "--path", result],
        stderr=subprocess.DEVNULL,
    )
    data = json.loads(raw)
    return {
        "passed": data.get("passedTests", 0),
        "failed": data.get("failedTests", 0),
        "skipped": data.get("skippedTests", 0),
        "total": data.get("totalTestCount", 0),
        "result": data.get("result", "unknown"),
    }


def phase_rows(path):
    rows = []
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            parts = line.split()
            if len(parts) == 2 and parts[1].isdigit():
                rows.append((parts[0], int(parts[1])))
    return rows


def main():
    result, timings = sys.argv[1], sys.argv[2]
    lines = ["### iOS tests", ""]
    try:
        counts = test_counts(result)
        lines.append(
            f"- **{counts['result']}**: {counts['passed']} passed, {counts['failed']} failed, "
            f"{counts['skipped']} skipped ({counts['total']} total; the skipped test is the "
            "opt-in screenshot generator)"
        )
    except Exception as exc:  # noqa: BLE001
        lines.append(f"- Test counts unavailable: {exc}")
    try:
        rows = phase_rows(timings)
        if rows:
            lines += ["", "| Phase | Seconds |", "| --- | ---: |"]
            lines += [f"| {name} | {seconds} |" for name, seconds in rows]
    except OSError as exc:
        lines.append(f"- Phase timings unavailable: {exc}")
    cache = os.environ.get("ZP_CACHE_STATUS")
    if cache:
        lines += ["", f"- DerivedData cache: **{cache}**"]
    text = "\n".join(lines) + "\n\n"
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as handle:
            handle.write(text)
    else:
        print(text)


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:  # noqa: BLE001
        print(f"warning: could not write test summary: {exc}", file=sys.stderr)
