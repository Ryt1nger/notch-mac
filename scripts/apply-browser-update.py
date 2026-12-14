#!/usr/bin/env python3
"""Merge browser/clock update on top of the installed lock-screen revision."""
from pathlib import Path
import datetime
import subprocess
import tempfile
import shutil

base = "ae6f630ce9af6419e0f740602f3de146a2dc3c70"
target = "origin/review/browser-clock"
root = Path.cwd()
def git(*args):
    return subprocess.check_output(["git", *args], cwd=root)
def blob(ref, name):
    r = subprocess.run(["git", "show", ref + ":" + name], cwd=root,
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    return r.stdout if r.returncode == 0 else None
changes = {}
names = git("diff", "--name-only", base, target, "--", "Sources", "Browser", "scripts", "README.md").decode().splitlines()
for name in names:
    p = root / name
    ours = p.read_bytes() if p.exists() else None
    before, after = blob(base, name), blob(target, name)
    if ours == after or before == after:
        continue
    if ours == before:
        changes[name] = after
        continue
    if None in (ours, before, after):
        raise SystemExit("Local conflict; no files changed: " + name)
    with tempfile.TemporaryDirectory() as d:
        paths = [Path(d)/n for n in ("ours", "base", "theirs")]
        for p2, data in zip(paths, (ours, before, after)):
            p2.write_bytes(data)
        r = subprocess.run(["git", "merge-file", "-p", *map(str, paths)], stdout=subprocess.PIPE)
        if r.returncode:
            raise SystemExit("Local merge conflict; no files changed: " + name)
        changes[name] = r.stdout
if not (root/"Sources/NotchMac/LockScreen.swift").exists():
    raise SystemExit("Install previous lock-screen update first.")
if any(data is None for data in changes.values()):
    raise SystemExit("Unexpected deletion; no files changed.")
backup = Path.home()/"Applications"/"Notch-backups"/datetime.datetime.now().strftime("%Y%m%d-%H%M%S-%f")/"source-before-browser"
for name in changes:
    p = root/name
    if p.exists():
        dest = backup/name
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(p,dest)
for name,data in changes.items():
    p = root/name
    p.parent.mkdir(parents=True,exist_ok=True)
    p.write_bytes(data)
print("Integrated browser and clock update; backup:",backup)
