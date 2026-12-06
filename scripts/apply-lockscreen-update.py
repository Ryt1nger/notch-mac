#!/usr/bin/env python3
"""Integrate review updates without resetting the dirty local worktree.

Run from the existing repository after fetching review/lockscreen-glass.
All merges are computed before writing anything. Local conflicts abort.
"""
from pathlib import Path
import datetime
import re
import shutil
import subprocess
import tempfile

root = Path.cwd()
glass = "86252b6729e1743c5352d3003142effb20e781fc"
timer = "d4291602f4779e73e710f0668b7c07ec34c849e7"
target = "origin/review/lockscreen-glass"
panel = "Sources/NotchMac/Panel.swift"
state = "Sources/NotchMac/State.swift"
changes = {}

def git(*args):
    return subprocess.check_output(["git", *args], cwd=root)

def blob(ref, name):
    r = subprocess.run(["git", "show", ref + ":" + name], cwd=root,
                       stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    return r.stdout if r.returncode == 0 else None

def current(name):
    if name in changes:
        return changes[name]
    p = root / name
    return p.read_bytes() if p.exists() else None

def merge(name, base, end):
    ours, before, after = current(name), blob(base, name), blob(end, name)
    if ours == after or before == after:
        return
    if ours == before:
        changes[name] = after
        return
    if None in (ours, before, after):
        raise SystemExit("Local file conflict: " + name)
    with tempfile.TemporaryDirectory() as d:
        paths = [Path(d) / n for n in ("ours", "base", "theirs")]
        for p, data in zip(paths, (ours, before, after)):
            p.write_bytes(data)
        r = subprocess.run(["git", "merge-file", "-p", *map(str, paths)],
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        if r.returncode:
            raise SystemExit("Local merge conflict, no files changed: " + name)
        changes[name] = r.stdout

def replace_once(text, old, new, label):
    if text.count(old) != 1:
        raise SystemExit("Unexpected local structure, no files changed: " + label)
    return text.replace(old, new, 1)

def stage(base, end, timer_stage):
    names = git("diff", "--name-only", base, end, "--", "Sources", "Tests", "README.md").decode().splitlines()
    for name in names:
        if name not in (panel, state):
            merge(name, base, end)
    p = current(panel).decode()
    s = current(state).decode()
    if timer_stage:
        if "let countdown = CountdownStore()" not in s:
            s, n = re.subn(r"(final class NotchState: ObservableObject\s*\{)",
                           r"\1\n    let countdown = CountdownStore()", s)
            if n != 1:
                raise SystemExit("Unexpected local State.swift")
        if "state.countdown.isActive ? max(144, state.activeExtra)" not in p:
            p, n = re.subn(r"geometry\.width\s*\+\s*state\.activeExtra",
                "geometry.width + (state.countdown.isActive ? max(144, state.activeExtra) : state.activeExtra)", p)
            if n != 1:
                raise SystemExit("Unexpected local active width")
        if "state.countdown.isActive" not in p.replace("state.countdown.isActive ? max(144, state.activeExtra)", ""):
            p, n = re.subn(r"media\.track\?\.playing\s*==\s*true",
                          "(media.track?.playing == true || state.countdown.isActive)", p)
            if n < 1:
                raise SystemExit("Unexpected local activity logic")
        changes[state] = s.encode()
    elif "lockScreen = LockScreenCoordinator" not in p:
        p = replace_once(p, "    private var previousMode: NotchMode = .idle",
            "    private var previousMode: NotchMode = .idle\n    private var desktopBlocked = false\n    private var lockScreen: LockScreenCoordinator?", "Panel properties")
        line = next((x for x in p.splitlines() if "screenObserver = NotificationCenter.default.addObserver" in x), None)
        if line is None:
            raise SystemExit("Unexpected screen observer")
        p = replace_once(p, line, line + "\n        lockScreen = LockScreenCoordinator(state: state, media: media) { [weak self] blocked in\n            self?.setDesktopBlocked(blocked)\n        }", "Panel observer")
        upstream = blob(end, panel).decode()
        method = upstream.split("    private func setDesktopBlocked(", 1)[1].split("    private func tick()", 1)[0]
        method = "    private func setDesktopBlocked(" + method
        if "var expansionProgress" in s:
            method = method.replace("        state.mode = .idle", "        state.expansionProgress = 0\n        state.mode = .idle")
        p = replace_once(p, "    private func tick() {", method + "    private func tick() {\n        guard !desktopBlocked else { return }", "Panel tick")
    changes[panel] = p.encode()

# Require the earlier glass review to have been applied. Do not silently drop it.
if "readPreferred" not in (current("Sources/NotchMac/NativeMedia.swift") or b"").decode():
    raise SystemExit("Earlier glass/music update is missing; no files changed.")
if current("Sources/NotchMac/Countdown.swift") is None:
    stage(glass, timer, True)
else:
    # Validate that the prior timer update is complete before layering the next one.
    if b"let countdown = CountdownStore()" not in current(state) or b"state.countdown.isActive" not in current(panel):
        raise SystemExit("Timer update is incomplete; no files changed.")
stage(timer, target, False)

backup = Path.home() / "Applications" / "Notch-backups" / datetime.datetime.now().strftime("%Y%m%d-%H%M%S-%f") / "source-before-lockscreen"
for name, data in changes.items():
    p = root / name
    if p.exists():
        saved = backup / name
        saved.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(p, saved)
    if data is None:
        raise SystemExit("Unexpected deletion: " + name)
for name, data in changes.items():
    p = root / name
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_bytes(data)
print("Integrated lock-screen update. Source backup:", backup)
