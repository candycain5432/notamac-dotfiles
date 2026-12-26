#!/usr/bin/env python3
"""Pending package updates for the lickintosh desktop dashboard (DashUpdates.qml).

  dashboard-updates.py           sync a private copy of the repo databases, ask
                                 the AUR, print the result as JSON
  dashboard-updates.py --local   skip the database sync: a quick recount after
                                 pacman installed or upgraded something

Official repos come from checkupdates (pacman-contrib). It syncs its own copy of
the databases, never pacman's real ones, so it needs no root and cannot cause a
partial upgrade. AUR updates come from `paru -Qua` (or `yay -Qua`).

The result is also cached in ~/.cache/lickintosh/dashboard-updates.json, so the
widget shows numbers at once after login. When a source can't be checked
(offline), its last good count is kept and an "error" field is added.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import time

CACHE = os.path.expanduser("~/.cache/lickintosh/dashboard-updates.json")
ANSI = re.compile(r"\x1b\[[0-9;]*m")
LINE = re.compile(r"^(\S+) (\S+) -> (\S+)( \[ignored\])?$")

# Updates worth naming on the widget: kernels, the GPU driver and the desktop
# itself. Exact names, except the NVIDIA driver family (nvidia-*, nvidia-580xx-*).
KERNELS = ("linux", "linux-lts", "linux-zen", "linux-hardened", "linux-rt")
NOTABLE = [KERNELS, "nvidia*", ("mesa",), ("hyprland",), ("quickshell", "quickshell-git"),
           ("systemd",), ("glibc",), ("pacman",), ("linux-firmware",)]
MAX_NOTABLE = 4
MAX_LIST = 60  # names for the island's Maintenance page


def parse(text):
    """`name old -> new` lines, minus packages held back by IgnorePkg."""
    out = []
    for raw in ANSI.sub("", text).splitlines():
        m = LINE.match(raw.strip())
        if m and not m.group(4):
            out.append({"name": m.group(1), "old": m.group(2), "new": m.group(3)})
    return out


def repo_updates(local):
    """checkupdates exits 0 with updates, 2 with none, 1 when it failed."""
    if not shutil.which("checkupdates"):
        return None, "checkupdates not installed (pacman-contrib)"
    args = ["checkupdates", "--nocolor"] + (["-n"] if local else [])
    r = subprocess.run(args, capture_output=True, text=True, timeout=180)
    if r.returncode == 1 and local:  # no synced copy yet: do a full check
        return repo_updates(False)
    if r.returncode not in (0, 2):
        msg = (r.stderr or "").strip().splitlines()
        return None, msg[-1] if msg else "checkupdates failed"
    return parse(r.stdout), None


def aur_helper():
    for h in ("paru", "yay"):
        if shutil.which(h):
            return h
    return None


def aur_updates(helper):
    """`-Qua` exits 1 both when nothing is outdated and when the AUR can't be
    reached; only the second one writes an error."""
    if not helper:
        return [], None  # nothing to check; the count is reported as null
    r = subprocess.run([helper, "-Qua", "--color", "never"],
                       capture_output=True, text=True, timeout=90)
    err = ANSI.sub("", r.stderr or "").strip()
    if r.returncode != 0 and "error" in err.lower():
        return None, err.splitlines()[-1][:160]
    return parse(r.stdout), None


def short(old, new):
    """Drop the epoch, and the pkgrel unless only the pkgrel changed."""
    def split(v):
        v = v.split(":", 1)[-1]
        ver, _, rel = v.rpartition("-")
        return (ver, rel) if ver else (v, "")
    (ov, orel), (nv, nrel) = split(old), split(new)
    if ov == nv:
        return f"{ov}-{orel}", f"{nv}-{nrel}"
    return ov, nv


def rank(name):
    for i, key in enumerate(NOTABLE):
        if name in key if isinstance(key, tuple) else name.startswith(key.rstrip("*")):
            return i
    return None


def notable(repo, aur):
    picked = []
    for src, pkgs in (("repo", repo), ("aur", aur)):
        for p in pkgs:
            r = rank(p["name"])
            if r is not None:
                old, new = short(p["old"], p["new"])
                picked.append((r, p["name"], {"name": p["name"], "old": old,
                                              "new": new, "aur": src == "aur"}))
    picked.sort(key=lambda t: (t[0], len(t[1]), t[1]))
    # One row per driver: nvidia-580xx-dkms and -utils move together.
    seen, out = set(), []
    for r, _, p in picked:
        key = (r, p["new"]) if r != 0 else p["name"]
        if key not in seen:
            seen.add(key)
            out.append(p)
    return out


def main():
    local = "--local" in sys.argv[1:]
    try:
        with open(CACHE) as f:
            old = json.load(f)
    except (OSError, ValueError):
        old = {}

    helper = aur_helper()
    repo, repo_err = repo_updates(local)
    aur, aur_err = aur_updates(helper)
    now = int(time.time())

    result = {
        "repo": len(repo) if repo is not None else old.get("repo"),
        "aur": None if not helper else len(aur) if aur is not None else old.get("aur"),
        "helper": helper,
        "hasPacman": bool(shutil.which("pacman")),
        "checkedAt": now if not local else old.get("checkedAt"),
        "syncedAt": old.get("syncedAt"),
    }
    if repo is not None and aur is not None:
        names = notable(repo, aur)
        result["notable"] = names[:MAX_NOTABLE]
        result["list"] = ([dict(p, aur=False) for p in repo] + [dict(p, aur=True) for p in aur])[:MAX_LIST]
        result["kernel"] = any(p["name"] in KERNELS for p in repo + aur)
        if not local:
            result["syncedAt"] = now
    else:  # keep the last good list rather than a half-empty one
        for k in ("notable", "list", "kernel"):
            if k in old:
                result[k] = old[k]
    errors = [e for e in (repo_err, aur_err) if e]
    if errors:
        result["error"] = " · ".join(errors)

    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    tmp = CACHE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(result, f)
    os.replace(tmp, CACHE)
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
