#!/usr/bin/env python3
"""Dotfiles and Syncthing for the island's Sync page (services/SyncState.qml).

  sync.py status    JSON: unsaved files, changes waiting on GitHub, recent saves,
                    and Syncthing's devices and folders. No network.
  sync.py fetch     ask GitHub first, then the same JSON
  sync.py pull      get the other machine's changes
  sync.py save      get them, then `dots save` (commit and push)

save and pull are started detached, because new shell files make the shell reload,
which would kill them halfway. They report in $XDG_RUNTIME_DIR/lickintosh-sync.json.

Getting changes never leaves conflict marks in a live config. Commits that still
have to be pushed are moved on top of the new ones in a scratch checkout, edits
that aren't saved yet are merged in memory, and when anything clashes the real
files are left exactly as they were.
"""
import fcntl
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from glob import glob

HOME = os.path.expanduser("~")
STATE = (os.environ.get("XDG_STATE_HOME") or HOME + "/.local/state") + "/dots"
RUN = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
REPORT = RUN + "/lickintosh-sync.json"
SHELL = "home/.config/quickshell/lickintosh/"

# Automatic light/dark switches the icon theme in these, on both machines, all
# the time: that alone is not a change worth saving, and never a clash.
THEMED = {"home/.config/gtk-3.0/settings.ini", "home/.config/gtk-4.0/settings.ini",
          "home/.config/qt6ct/qt6ct.conf"}
THEME_LINE = re.compile(r"^[+-]\s*(gtk-icon-theme-name|gtk-application-prefer-dark-theme|icon_theme)\s*=")


class Stop(Exception):
    """Ends save/pull. The key is what the page says, files is what it's about."""

    def __init__(self, key, files=(), detail=""):
        super().__init__(key)
        self.key, self.files, self.detail = key, list(files), detail


def find_repo():
    given = os.environ.get("DOTS_DIR")
    script = os.path.realpath(HOME + "/.local/bin/dots")
    for path in (given, os.path.normpath(script + "/../../../.."), HOME + "/.dotfiles"):
        if path and os.path.isdir(path + "/.git") and os.path.isfile(path + "/links"):
            return path
    return None


REPO = find_repo()


def git(*args, check=True, cwd=None, raw=False, timeout=60, **kw):
    env = dict(os.environ, LC_ALL="C", GIT_TERMINAL_PROMPT="0", GIT_OPTIONAL_LOCKS="0",
               GIT_EDITOR="true", GIT_SSH_COMMAND="ssh -oBatchMode=yes")
    r = subprocess.run(["git", "-C", cwd or REPO, *args], capture_output=True, env=env, timeout=timeout, **kw)
    if check and r.returncode:
        raise Stop("failed", detail=r.stderr.decode(errors="replace").strip()[-300:])
    return r if not check else r.stdout if raw else r.stdout.decode(errors="replace")


# ─── reading ─────────────────────────────────────────────────────────────────

def upstream():
    r = git("rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}", check=False)
    return r.stdout.decode().strip() if r.returncode == 0 else ""


def dirty():
    """Paths that differ from the last save → status letter."""
    out, res = git("status", "--porcelain", "-z", "--untracked-files=all").split("\0"), {}
    i = 0
    while i < len(out):
        if len(out[i]) > 3:
            code, path = out[i][:2], out[i][3:]
            res[path] = "A" if code == "??" else code.strip()[:1]
            if code[0] in "RC":     # the old name follows
                i += 1
        i += 1
    return res


def theme_only(path):
    if path not in THEMED:
        return False
    diff = git("diff", "HEAD", "-U0", "--", path)
    lines = [l for l in diff.splitlines() if l[:1] in "+-" and not l.startswith(("+++", "---"))]
    return bool(lines) and all(THEME_LINE.match(l) for l in lines)


def label(path):
    """What the page calls a file: its name, and what it belongs to."""
    p = path[5:] if path.startswith("home/") else path
    if p.startswith(".config/quickshell/lickintosh/"):
        group = "shell"
    elif p.startswith(".config/"):
        group = p.split("/")[1] if p.count("/") > 1 else ".config"
    elif p.startswith(".local/bin/"):
        group = "bin"
    else:
        group = os.path.dirname(p).split("/")[0]
    name = os.path.basename(p)
    return {"name": name, "group": group if group != name else ""}


def commits(spec, n):
    out = git("log", f"-{n}", "--format=%h%x09%ct%x09%s", *spec)
    rows = [l.split("\t", 2) for l in out.splitlines() if l.count("\t") >= 2]
    return [{"id": a, "at": int(b), "text": c} for a, b, c in rows]


def counts(up):
    ahead, behind = git("rev-list", "--left-right", "--count", f"HEAD...{up}").split()
    return int(ahead), int(behind)


def unfinished():
    """A merge or rebase someone still has to finish by hand."""
    d = git("rev-parse", "--absolute-git-dir").strip()
    return any(os.path.exists(os.path.join(d, n))
               for n in ("rebase-merge", "rebase-apply", "MERGE_HEAD", "CHERRY_PICK_HEAD"))


def repo_status():
    if not REPO:
        return None
    try:
        up = upstream()
        ahead, behind = counts(up) if up else (0, 0)
        files = []
        for path, code in dirty().items():
            if not theme_only(path):
                files.append(dict(label(path), code=code))
        fetched = os.path.join(git("rev-parse", "--absolute-git-dir").strip(), "FETCH_HEAD")
        return {
            "files": files[:40], "count": len(files),
            "ahead": ahead, "behind": behind,
            "incoming": commits([f"HEAD..{up}"], 5) if behind else [],
            "incomingId": git("rev-parse", "--short", up).strip() if behind else "",
            "recent": commits(["HEAD"], 6),
            "fetchedAt": int(os.stat(fetched).st_mtime) if os.path.exists(fetched) else 0,
            "unfinished": unfinished(),
            "upstream": up,
        }
    except (Stop, subprocess.TimeoutExpired, ValueError) as e:
        return {"error": getattr(e, "detail", "") or str(e), "files": [], "count": 0, "ahead": 0,
                "behind": 0, "incoming": [], "recent": [], "fetchedAt": 0}


def when(text):
    """Syncthing's RFC 3339 time → seconds; 0 for never."""
    try:
        from datetime import datetime
        t = datetime.fromisoformat(text).timestamp()
        return int(t) if t > 86400 else 0
    except (ValueError, TypeError):
        return 0


def ssh_hosts():
    """Host → HostName from ~/.ssh/config, without wildcards."""
    hosts, names = {}, []
    try:
        with open(HOME + "/.ssh/config") as f:
            for line in f:
                word, _, rest = line.strip().partition(" ")
                if word.lower() == "host":
                    names = [n for n in rest.split() if not set(n) & set("*?!")]
                    hosts.update({n: "" for n in names})
                elif word.lower() == "hostname":
                    hosts.update({n: rest.strip() for n in names})
    except OSError:
        pass
    return hosts


def syncthing():
    for base in (os.environ.get("XDG_STATE_HOME") or HOME + "/.local/state", HOME + "/.config"):
        path = base + "/syncthing/config.xml"
        if os.path.isfile(path):
            break
    else:
        return None
    try:
        gui = ET.parse(path).getroot().find("gui")
        key, addr = gui.findtext("apikey"), gui.findtext("address") or "127.0.0.1:8384"
        scheme = "https" if gui.get("tls") == "true" else "http"
        port = addr.rsplit(":", 1)[-1]
    except (ET.ParseError, OSError, AttributeError):
        return None

    def ask(what, **q):
        url = f"{scheme}://127.0.0.1:{port}/rest/{what}" + ("?" + urllib.parse.urlencode(q) if q else "")
        with urllib.request.urlopen(urllib.request.Request(url, headers={"X-API-Key": key}), timeout=3) as r:
            return json.load(r)

    try:
        cfg, me = ask("config"), ask("system/status")["myID"]
        links, seen, last = ask("system/connections")["connections"], ask("stats/device"), ask("stats/folder")
    except (OSError, ValueError, KeyError):
        return {"running": False, "devices": [], "folders": []}

    hosts, devices, folders = ssh_hosts(), [], []
    for d in cfg["devices"]:
        i = d["deviceID"]
        if i == me:
            continue
        link = links.get(i, {})
        ip = link.get("address", "").rsplit(":", 1)[0].strip("[]")
        ssh = next((h for h, name in hosts.items()
                    if h.lower() == d["name"].lower() or ip and name == ip), "")
        devices.append({"name": d["name"] or i[:7], "online": bool(link.get("connected")),
                        "near": bool(link.get("isLocal")), "paused": bool(d.get("paused")),
                        "seen": when(seen.get(i, {}).get("lastSeen")), "ssh": ssh})
    for f in cfg["folders"]:
        try:
            st = ask("db/status", folder=f["id"])
            # What the others still have to get from here.
            left = sum(ask("db/completion", folder=f["id"], device=x["deviceID"]).get("needItems", 0)
                       for x in f["devices"] if x["deviceID"] != me)
        except (OSError, ValueError):
            st, left = {}, 0
        where = os.path.expanduser(f["path"])
        folders.append({"name": f["label"] or f["id"], "paused": bool(f.get("paused")),
                        "state": st.get("state", ""), "error": bool(st.get("error") or st.get("pullErrors")),
                        "need": st.get("needTotalItems", 0), "left": left,
                        "at": when(last.get(f["id"], {}).get("lastFile", {}).get("at")),
                        "conflicts": len(glob(os.path.join(glob_escape(where), "*.sync-conflict-*")))})
    return {"running": True, "devices": devices, "folders": folders}


def glob_escape(p):
    return re.sub(r"([*?[])", r"[\1]", p)


def status():
    return {"repo": repo_status(), "sync": syncthing()}


# ─── getting changes ─────────────────────────────────────────────────────────

def fetch():
    r = git("fetch", "--quiet", check=False, timeout=40)
    if r.returncode:
        text = r.stderr.decode(errors="replace").strip()
        raise Stop("offline" if re.search(r"resolve host|unable to access|timed out|unreachable|Connection", text)
                   else "failed", detail=text[-300:])


def rebased(up):
    """The unpushed commits on top of `up`, made in a scratch checkout."""
    tmp = tempfile.mkdtemp(prefix="dots-sync-")
    tree = tmp + "/tree"
    try:
        git("worktree", "add", "--quiet", "--detach", tree, "HEAD")
        r = git("rebase", "--quiet", up, check=False, cwd=tree)
        if r.returncode:
            clash = git("diff", "--name-only", "--diff-filter=U", cwd=tree).splitlines()
            git("rebase", "--abort", check=False, cwd=tree)
            raise Stop("clash" if clash else "failed", clash, r.stderr.decode(errors="replace")[-300:])
        return git("rev-parse", "HEAD", cwd=tree).strip()
    finally:
        git("worktree", "remove", "--force", tree, check=False)
        shutil.rmtree(tmp, ignore_errors=True)
        git("worktree", "prune", check=False)


def content(rev, path):
    """A file as it would be checked out (with this machine's home folder)."""
    r = git("cat-file", "--filters", f"{rev}:{path}", check=False)
    return r.stdout if r.returncode == 0 else None


def merged(path, target):
    """This machine's unsaved edits on top of target's version, or None if they clash."""
    try:
        with open(os.path.join(REPO, path), "rb") as f:
            mine = f.read()
    except OSError:
        return None
    base, theirs = content("HEAD", path), content(target, path)
    if theirs is None:
        return None
    if mine == theirs:
        return mine
    if base is None:
        return None
    if theme_only(path):            # their file, with this machine's icon theme
        own = {l.partition("=")[0].strip(): l for l in mine.decode().splitlines(True) if THEME_LINE.match("+" + l)}
        return "".join(own.get(l.partition("=")[0].strip(), l) for l in theirs.decode().splitlines(True)).encode()
    with tempfile.TemporaryDirectory() as d:
        for name, data in (("mine", mine), ("base", base), ("theirs", theirs)):
            with open(f"{d}/{name}", "wb") as f:
                f.write(data)
        r = subprocess.run(["git", "merge-file", "-p", "mine", "base", "theirs"],
                           cwd=d, capture_output=True)
        return r.stdout if r.returncode == 0 else None


def integrate(up):
    """Bring the branch up to date with `up`. Returns (commits, changed files)."""
    ahead, behind = counts(up)
    if not behind:
        return 0, {}
    target = rebased(up) if ahead else git("rev-parse", up).strip()
    out = git("diff", "--name-status", "-z", "--no-renames", "HEAD", target).split("\0")
    changed = dict(zip(out[1::2], out[0::2]))

    # Unsaved edits to files that change too: merge them first, on the side.
    mine, clash = {}, []
    for path in dirty():
        if path in changed:
            data = merged(path, target)
            if data is None:
                clash.append(path)
            else:
                mine[path] = data
    if clash:
        raise Stop("clash", clash)

    keep = f"{STATE}/sync-backup/{time.strftime('%Y%m%d-%H%M%S')}"
    tracked = []
    for path in mine:
        os.makedirs(os.path.dirname(f"{keep}/{path}"), exist_ok=True)
        shutil.copy2(os.path.join(REPO, path), f"{keep}/{path}")
        if content("HEAD", path) is not None:
            tracked.append(path)
        else:                       # not in git here yet, but it is over there
            os.unlink(os.path.join(REPO, path))
    try:
        if tracked:
            git("checkout", "--quiet", "HEAD", "--", *tracked)
        git("reset", "--quiet", "--keep", target)
    except Stop:
        for path in mine:
            shutil.copy2(f"{keep}/{path}", os.path.join(REPO, path))
        raise
    for path, data in mine.items():
        with open(os.path.join(REPO, path), "wb") as f:
            f.write(data)
    return behind, changed


def apply(changed):
    """Make what arrived take effect. True when the shell has to restart."""
    subprocess.run([REPO + "/home/.local/bin/dots", "link"], capture_output=True)
    if any(p.startswith("home/.config/hypr/") for p in changed):
        subprocess.run(["hyprctl", "reload"], capture_output=True)
    # A live reload picks up edited files, but not always added or removed ones.
    return any(c in "AD" and p.startswith(SHELL) and p.endswith((".qml", ".js")) for p, c in changed.items())


def restart_shell(n):
    r = subprocess.run(["qs", "-c", "lickintosh", "ipc", "call", "lock", "isLocked"], capture_output=True, text=True)
    if r.stdout.strip() != "false":     # never while the screen is locked
        return
    subprocess.Popen(["setsid", "-f", "sh", "-c",
                      'sleep 9; notify-send -a Dotfiles "$1" "$2"', "sh", "Dotfiles updated",
                      f"Got {n} change{'s' if n != 1 else ''} from your other computer."],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    # Not `qs kill`: Quickshell can crash while it cleans up after itself.
    try:
        r = subprocess.run(["qs", "-c", "lickintosh", "list", "--json"], capture_output=True, text=True)
        for q in json.loads(r.stdout):
            os.kill(int(q["pid"]), signal.SIGTERM)
    except (ValueError, KeyError, TypeError, OSError):
        return
    cmd = "sleep 2; sh ~/.config/quickshell/lickintosh/tools/lickintosh-start"
    subprocess.run(["hyprctl", "dispatch", f'hl.dsp.exec_cmd("{cmd}")'], capture_output=True)


# ─── save and pull ───────────────────────────────────────────────────────────

def report(**what):
    with open(REPORT + ".tmp", "w") as f:
        json.dump(dict(what, pid=os.getpid(), at=time.time()), f)
    os.replace(REPORT + ".tmp", REPORT)


def dots_save():
    r = subprocess.run([REPO + "/home/.local/bin/dots", "save"], capture_output=True, text=True,
                       env=dict(os.environ, GIT_TERMINAL_PROMPT="0"), stdin=subprocess.DEVNULL)
    if r.returncode:
        text = (r.stderr + r.stdout).strip()
        if "key, token or private link" in text:
            raise Stop("secret", detail=text[-400:])
        if "GitHub refuses files over" in text:
            raise Stop("big", detail=text[-400:])
        # A push that didn't get through leaves the commit; it's pushed below.
        if "committed" not in r.stdout:
            raise Stop("failed", detail=text[-300:])


def work(action):
    if not REPO:
        raise Stop("failed", detail="no dotfiles repo")
    if unfinished():
        raise Stop("unfinished")
    up = upstream()
    if not up:
        raise Stop("failed", detail="the branch has no upstream")
    report(running=True, action=action, step="get")
    fetch()
    got, changed = integrate(up)
    restart = apply(changed) if changed else False
    saved = 0
    try:
        if action == "save":
            report(running=True, action=action, step="save", got=got)
            saved = len([p for p in dirty() if not theme_only(p)])
            if saved or dirty():
                dots_save()
            if counts(up)[0]:
                r = git("push", "--quiet", check=False, timeout=60)
                if r.returncode:
                    raise Stop("push", detail=r.stderr.decode(errors="replace").strip()[-300:])
    finally:
        if restart:
            restart_shell(got)
    return {"got": got, "saved": saved}


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else "status"
    if what in ("save", "pull"):
        lock = open(RUN + "/lickintosh-sync.lock", "w")
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            return
        try:
            report(running=False, action=what, ok=True, **work(what))
        except Stop as e:
            report(running=False, action=what, ok=False, why=e.key,
                   files=[os.path.basename(f) for f in e.files], detail=e.detail)
        except Exception as e:  # the page must never wait forever
            report(running=False, action=what, ok=False, why="failed", files=[], detail=str(e)[-300:])
        return
    offline = False
    if what == "fetch" and REPO:
        try:
            fetch()
        except (Stop, subprocess.TimeoutExpired):
            offline = True
    print(json.dumps(dict(status(), offline=offline)))


if __name__ == "__main__":
    main()
