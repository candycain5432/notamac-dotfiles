#!/usr/bin/env python3
"""Caches and upkeep for the island's Maintenance page (services/MaintenanceState.qml).

  maintenance.py status        JSON: size of each cache, restart needed, last
                               update, unused packages, snapshots, failed services
  maintenance.py clear ID...   empty these caches, then print the same JSON plus
                               "freed" (bytes) and "errors" ({id: reason})

The last status is kept in ~/.cache/lickintosh/maintenance.json, so the page has
numbers at once. Only things that are downloaded or built again when needed are listed. Package
files keep the installed version and the one before it, so a bad update can still
be downgraded; that is the only cache that needs the admin password (pkexec).
"""
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

HOME = os.path.expanduser("~")
CACHE = os.environ.get("XDG_CACHE_HOME") or HOME + "/.cache"
PKG_DIR = "/var/cache/pacman/pkg"
KEEP = "2"
LAST = CACHE + "/lickintosh/maintenance.json"

# id → folders whose contents can go
DIRS = {
    "aur": [CACHE + "/paru/clone", CACHE + "/yay"],
    "python": [CACHE + "/uv", CACHE + "/pip"],
    "misc": [CACHE + "/go-build", CACHE + "/thumbnails"],
    "kdenlive": [CACHE + "/kdenlive/proxy"],
}
# Programs that may be using the folder right now
USERS = {"aur": ["paru", "yay", "makepkg"], "python": ["uv", "pip"], "misc": ["go"],
         "kdenlive": ["kdenlive", "kdenlive_render", "melt"]}
ORDER = ["packages", "aur", "python", "misc", "kdenlive"]


def run(args, timeout=60):
    env = dict(os.environ, LC_ALL="C")
    try:
        r = subprocess.run(args, capture_output=True, text=True, timeout=timeout, env=env)
        return r.returncode, r.stdout
    except (OSError, subprocess.TimeoutExpired):
        return 127, ""


def du(paths):
    paths = [p for p in paths if os.path.isdir(p) and not os.path.islink(p)]
    if not paths:
        return 0
    _, out = run(["du", "-s", "--block-size=1", "--"] + paths, 120)
    return sum(int(l.split("\t")[0]) for l in out.splitlines() if l[:1].isdigit())


def old_packages():
    """Bytes in package files paccache would remove."""
    if not shutil.which("paccache"):
        return 0
    names = set()
    for extra in (["-k", KEEP], ["-u", "-k", "0"]):
        _, out = run(["paccache", "-d", "-v"] + extra)
        names.update(l.strip() for l in out.splitlines() if ".pkg.tar" in l)
    total = 0
    for n in names:
        try:
            total += os.stat(os.path.join(PKG_DIR, os.path.basename(n))).st_size
        except OSError:
            pass
    return total


def caches():
    out = []
    with ThreadPoolExecutor(3) as pool:
        old = pool.submit(old_packages)
        sizes = dict(zip(ORDER, pool.map(lambda i: du(DIRS.get(i, [PKG_DIR])), ORDER)))
        old = old.result()
    for i in ORDER:
        total = sizes[i]
        free = old if i == "packages" else total
        if free >= 1 << 20 or i == "packages" and total:
            out.append({"id": i, "total": total, "free": free})
    return out


def snapshots():
    """Newest snapshot of the system, and how many there are."""
    code, out = run(["snapper", "-c", "root", "--machine-readable", "json",
                     "list", "--disable-used-space"])
    if code != 0:
        return None
    try:
        rows = [r for r in next(iter(json.loads(out).values())) if r.get("date")]
        if not rows:
            return {"count": 0, "last": None}
        last = max(time.mktime(time.strptime(r["date"], "%Y-%m-%d %H:%M:%S")) for r in rows)
        return {"count": len(rows), "last": int(last)}
    except (ValueError, StopIteration, AttributeError):
        return None


def last_update():
    try:
        with open("/var/log/pacman.log", errors="replace") as f:
            found = re.findall(r"^\[([^\]]+)\] \[PACMAN\] starting full system upgrade", f.read(), re.M)
        return int(time.mktime(time.strptime(found[-1][:19], "%Y-%m-%dT%H:%M:%S"))) if found else None
    except (OSError, ValueError):
        return None


def failed():
    names = []
    for scope in ([], ["--user"]):
        _, out = run(["systemctl"] + scope + ["--failed", "--no-legend", "--plain"])
        names += [l.split()[0] for l in out.splitlines() if l.strip()]
    return names


def status():
    with ThreadPoolExecutor(4) as pool:
        jobs = [pool.submit(f) for f in (caches, snapshots, failed, lambda: run(["pacman", "-Qdtq"])[1])]
        sizes, snaps, bad, orphans = [j.result() for j in jobs]
    res = {
        "caches": sizes,
        # pacman removes the running kernel's modules when it installs a new one
        "reboot": not os.path.isdir("/usr/lib/modules/" + os.uname().release),
        "lastUpdate": last_update(),
        "orphans": len(orphans.split()),
        "snapshots": snaps,
        "failed": bad,
        # changes whenever a package is installed, upgraded or removed
        "dbTime": int(os.stat("/var/lib/pacman/local").st_mtime) if os.path.isdir("/var/lib/pacman/local") else 0,
    }
    try:
        os.makedirs(os.path.dirname(LAST), exist_ok=True)
        with open(LAST + ".tmp", "w") as f:
            json.dump(res, f)
        os.replace(LAST + ".tmp", LAST)
    except OSError:
        pass
    return res


def in_use(names):
    for n in names:
        if run(["pgrep", "-u", str(os.getuid()), "-x", n[:15]])[0] == 0:
            return n
    return None


def _retry(func, path, _exc):
    """Some build folders are read-only (Go modules): unlock, try again."""
    try:
        os.chmod(os.path.dirname(path), stat.S_IRWXU)
        func(path)
    except OSError:
        pass


def empty(folder):
    # The folder itself stays; a link is never followed.
    if os.path.islink(folder) or not os.path.isdir(folder):
        return
    for e in os.scandir(folder):
        if e.is_dir(follow_symlinks=False):
            shutil.rmtree(e.path, onerror=_retry)
        else:
            try:
                os.unlink(e.path)
            except OSError:
                pass


def clear(i):
    """None when done, otherwise the reason it wasn't."""
    if i == "packages":
        if old_packages() == 0:
            return None
        if os.path.exists("/var/lib/pacman/db.lck"):
            return "busy:pacman"
        code = subprocess.run(["pkexec", "/bin/sh", "-c",
                               "paccache -r -k %s && paccache -r -u -k 0" % KEEP],
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode
        return None if code == 0 else "cancelled" if code in (126, 127) else "failed"
    if i not in DIRS:
        return "unknown"
    user = in_use(USERS[i])
    if user:
        return "busy:" + user
    for folder in DIRS[i]:
        empty(folder)
    return "failed" if du(DIRS[i]) >= 1 << 20 else None


def main():
    if sys.argv[1:2] == ["clear"]:
        ids = [i for i in ORDER if i in sys.argv[2:]]
        ids.sort(key=lambda i: i == "packages")  # password question last
        before = {c["id"]: c["total"] for c in caches()}
        errors = {i: e for i, e in ((i, clear(i)) for i in ids) if e}
        res = status()
        after = {c["id"]: c["total"] for c in res["caches"]}
        res["freed"] = sum(max(0, before.get(i, 0) - after.get(i, 0)) for i in ids)
        res["errors"] = errors
    else:
        res = status()
    print(json.dumps(res))


if __name__ == "__main__":
    main()
