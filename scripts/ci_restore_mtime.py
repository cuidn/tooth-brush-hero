#!/usr/bin/env python3
"""Set every tracked file's modification time to the time of its last commit.

A fresh `git checkout` stamps all files with "now", which makes a restored
DerivedData cache look stale and forces a full rebuild. With commit times,
unchanged files keep the mtime they had when the cache was written, while files
changed since then get a new one, so Xcode's incremental build only recompiles
what really changed. Needs full git history (actions/checkout fetch-depth: 0).

Do not run this in a working tree with uncommitted edits: it would move their
mtimes back to the last commit time.
"""
import os
import subprocess
import sys


def git(*args):
    return subprocess.check_output(["git", *args], text=True)


def main():
    root = git("rev-parse", "--show-toplevel").strip()
    os.chdir(root)
    if git("rev-parse", "--is-shallow-repository").strip() == "true":
        sys.exit("FAIL: shallow clone; use actions/checkout with fetch-depth: 0")

    tracked = set(git("ls-files", "-z").split("\0")) - {""}
    stamp = None
    restored = 0
    # Newest commit first: the first time a file shows up is its last change.
    for line in git("log", "--format=@%ct", "--name-only", "--no-renames", "-z", "HEAD").split("\0"):
        for entry in line.split("\n"):
            if entry.startswith("@"):
                stamp = int(entry[1:])
            elif entry and entry in tracked and stamp is not None:
                tracked.discard(entry)
                if os.path.lexists(entry):
                    os.utime(entry, (stamp, stamp), follow_symlinks=False)
                    restored += 1
    print(f"OK: restored modification times for {restored} files")


if __name__ == "__main__":
    main()
