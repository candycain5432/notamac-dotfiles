#!/usr/bin/env python3
"""Long-running jobs for the island (services/JobsState.qml).

Prints a line of JSON, {"jobs": [...]}, whenever something changed, until the
shell that started it is gone. Jobs come from:

  $XDG_RUNTIME_DIR/lickintosh-jobs/*.json   programs that report themselves
  the tmux session "update"                 a system update started with `up`
  pacman                                    any other install or upgrade
  kdenlive_render                           Kdenlive renders

A program reports by writing NAME.json there (write NAME.tmp, then rename). Only
when the folder exists: without this shell nobody would clean it up.
  {"title": "Holiday.mp4", "kind": "download", "detail": "3.1 MB/s",
   "eta": 95, "progress": 0.42, "state": "running", "pid": 1234, "started": 1798250000,
   "path": "/home/me/Videos/Holiday.mp4", "quiet": true}
state: running, waiting (needs the user), done, failed. progress and eta
(seconds) can be left out.
quiet: the program sends its own notification at the end. Delete the file to
withdraw the job; it also goes when pid is no longer running.

A job: {id, kind, title, detail, progress, eta, state, started, ended, path, quiet}
"""
import json
import os
import re
import select
import subprocess
import sys
import time

RUN = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
JOBS = RUN + "/lickintosh-jobs"
UID = os.getuid()
TMUX = f"{os.environ.get('TMUX_TMPDIR') or '/tmp'}/tmux-{UID}/default"
KEEP_DONE = 30 * 60


def alive(pid):
    return bool(pid) and os.path.exists(f"/proc/{pid}")


def size(n):
    return f"{n / (1 << 30):.1f} GB" if n >= 1000 << 20 else f"{n / (1 << 20):.0f} MB"


# ─── programs that report themselves ─────────────────────────────────────────

def from_files(finished):
    out = []
    try:
        names = [n for n in os.listdir(JOBS) if n.endswith(".json")]
    except OSError:
        return out
    for n in names:
        path = os.path.join(JOBS, n)
        try:
            with open(path) as f:
                d = json.load(f)
            if not isinstance(d, dict) or not isinstance(d.get("title"), str):
                raise ValueError
        except OSError:
            continue
        except ValueError:
            os.unlink(path)
            continue
        state = d.get("state") if d.get("state") in ("running", "waiting", "done", "failed") else "running"
        p = d.get("progress")
        job = {"id": n[:-5], "kind": str(d.get("kind") or "other"), "title": d["title"],
               "detail": str(d.get("detail") or ""), "state": state,
               "progress": min(1, max(0, float(p))) if isinstance(p, (int, float)) else None,
               "eta": int(d["eta"]) if isinstance(d.get("eta"), (int, float)) else None,
               "started": d.get("started") or time.time(),
               "path": str(d.get("path") or ""), "quiet": bool(d.get("quiet"))}
        if state in ("done", "failed"):
            job["ended"] = time.time()
            finished[job["id"]] = job
            os.unlink(path)
        elif not alive(d.get("pid")):
            os.unlink(path)     # it was killed: nothing to say about it
        else:
            out.append(job)
    return out


# ─── system update ───────────────────────────────────────────────────────────

STAGES = [
    ("total", re.compile(r"^\s*Total \(\s*(\d+)/(\d+)\).*?(\d+)%")),
    ("packages", re.compile(r"^\(\s*(\d+)/(\d+)\) (upgrading|installing|reinstalling|downgrading|removing) (\S+)")),
    ("checks", re.compile(r"^\(\s*(\d+)/(\d+)\) (?:checking|loading)\b")),
    ("hooks", re.compile(r"^\(\s*(\d+)/(\d+)\) \S+")),
    ("make", re.compile(r"^==> Making package: (\S+)")),
    ("made", re.compile(r"^==> Finished making: (\S+)")),
    ("sync", re.compile(r"^:: Synchroni[sz]ing package databases")),
    ("review", re.compile(r"^:: (?:Calculating|Looking for|Resolving|Downloading PKGBUILDs)")),
]
# What compilers print while they work: cargo, ninja, cmake
BUILD = [re.compile(r"^\s*Building \[[=> ]*\]\s+(\d+)/(\d+)"), re.compile(r"^\[(\d+)/(\d+)\] "),
         re.compile(r"^\[\s*(\d+)%\] ")]
ASKS = re.compile(r"(^\[sudo\] password for |\[[YyNn]/[YyNn]\]\s*$|^==> .*\?\s*$|^Enter a (?:number|selection))")
ENDED = re.compile(r"^Update finished \(exit (\d+)\)")


def parse_update(text):
    """The end of the terminal → what the update is doing now."""
    lines = [l.rstrip() for l in text.splitlines() if l.strip()]
    if not lines:
        return {"state": "running", "stage": "start"}
    for l in lines[-3:]:
        m = ENDED.match(l)
        if m:
            return {"state": "done" if m[1] == "0" else "failed", "stage": "end", "code": int(m[1])}
    if ASKS.search(lines[-1]):
        return {"state": "waiting", "stage": "password" if "password" in lines[-1] else "question"}
    for i in range(len(lines) - 1, -1, -1):
        for name, rx in STAGES:
            m = rx.match(lines[i])
            if not m:
                continue
            if name == "make":
                res = {"state": "running", "stage": "make", "name": m[1]}
                for l in reversed(lines[i:]):
                    b = next((b for b in (r.match(l) for r in BUILD) if b), None)
                    if b:
                        g = b.groups()
                        res["progress"] = int(g[0]) / max(1, int(g[1])) if len(g) > 1 else int(g[0]) / 100
                        break
                return res
            if name in ("made", "sync", "review"):
                return {"state": "running", "stage": name, "name": m[1] if m.groups() else ""}
            res = {"state": "running", "stage": name, "n": int(m[1]), "of": int(m[2])}
            res["progress"] = int(m[3]) / 100 if name == "total" else (res["n"] - 1) / max(1, res["of"])
            if name == "packages":
                res["name"] = m[4]
            return res
    return {"state": "running", "stage": "start"}


def tmux(*args):
    r = subprocess.run(["tmux", "-S", TMUX, *args], capture_output=True, text=True, timeout=5)
    return r.stdout if r.returncode == 0 else None


def from_update():
    if not os.path.exists(TMUX):
        return None
    born = tmux("display-message", "-p", "-t", "=update:", "#{session_created}")
    if not born or not born.strip().isdigit():
        return None
    text = tmux("capture-pane", "-p", "-J", "-t", "=update:", "-S", "-40")
    if text is None:
        return None
    got = parse_update(text)
    return dict(got, id="update-" + born.strip(), kind="update", title="", detail="", path="", quiet=False,
                progress=got.get("progress"), started=int(born))


# ─── pacman and Kdenlive, found among the processes ──────────────────────────

names = {}      # pid → (name, times read)


def processes(wanted):
    """Running processes with these names. A name is read twice, because a new
    process still has its parent's until it runs its own program."""
    global names
    found, now = {}, {}
    for pid in os.listdir("/proc"):
        if pid[0] not in "123456789":
            continue
        name, reads = names.get(pid, ("", 0))
        if reads < 2:
            try:
                with open(f"/proc/{pid}/comm") as f:
                    name = f.read(16).rstrip("\n")
            except OSError:
                continue
        now[pid] = (name, reads + 1)
        if name in wanted:
            found.setdefault(name, []).append(int(pid))
    names = now
    return found


BOOT = next(int(l.split()[1]) for l in open("/proc/stat") if l.startswith("btime"))


def started(pid):
    try:
        with open(f"/proc/{pid}/stat") as f:
            return BOOT + int(f.read().rsplit(")", 1)[1].split()[19]) / os.sysconf("SC_CLK_TCK")
    except (OSError, ValueError, IndexError):
        return time.time()


def last_installed():
    try:
        with open("/var/log/pacman.log", "rb") as f:
            f.seek(max(0, os.fstat(f.fileno()).st_size - 4000))
            hits = re.findall(rb"\[ALPM\] (?:installed|upgraded|reinstalled|downgraded|removed) (\S+)", f.read())
        return hits[-1].decode() if hits else ""
    except OSError:
        return ""


renders = {}    # pid → target file


def render_target(pid):
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            args = [a.decode(errors="replace") for a in f.read().split(b"\0")]
    except OSError:
        return ""
    if "delivery" not in args:      # timeline previews are not worth a mention
        return ""
    for i, a in enumerate(args):
        if a in ("-o", "--output") and i + 1 < len(args):
            return args[i + 1]
        if a.startswith("--output="):
            return a[9:]
    try:
        with open(args[args.index("delivery") + 2], errors="replace") as f:
            m = re.search(r'<consumer\b[^>]*\btarget="([^"]+)"', f.read(1 << 20))
        return m[1].replace("&amp;", "&").replace("&apos;", "'") if m else ""
    except (OSError, IndexError):
        return ""


def from_processes(finished, updating):
    out = []
    locked = os.path.exists("/var/lib/pacman/db.lck")
    procs = processes({"kdenlive_render", "pacman"})
    if locked and not updating and procs.get("pacman"):
        pid = min(procs["pacman"])
        out.append({"id": f"pacman-{pid}", "kind": "install", "title": "", "detail": last_installed(),
                    "progress": None, "state": "running", "started": started(pid), "path": "", "quiet": True})
    now = {}
    for pid in procs.get("kdenlive_render", []):
        target = renders[pid]["path"] if pid in renders else render_target(pid)
        if not target:
            continue
        now[pid] = True
        job = renders.setdefault(pid, {
            "id": f"render-{pid}", "kind": "render", "title": os.path.basename(target), "progress": None,
            "state": "running", "started": started(pid), "path": target, "quiet": True})
        try:
            job["detail"] = size(os.stat(target).st_size)
        except OSError:
            job["detail"] = ""
        out.append(dict(job))
    for pid in [p for p in renders if p not in now]:
        job = renders.pop(pid)
        # An aborted render deletes its file.
        if os.path.exists(job["path"]) and os.stat(job["path"]).st_size:
            finished[job["id"]] = dict(job, state="done", progress=1, ended=time.time(),
                                       detail=size(os.stat(job["path"]).st_size))
    return out


# ─── loop ────────────────────────────────────────────────────────────────────

def main():
    os.makedirs(JOBS, mode=0o700, exist_ok=True)
    parent, last, finished = os.getppid(), None, {}
    # After a crash the shell starts over under the same process id, so also
    # stop once nobody reads this any more.
    reader = select.poll()
    reader.register(1, 0)
    while os.getppid() == parent and not reader.poll(0):
        files = from_files(finished)
        update = from_update()
        if update and update["state"] in ("done", "failed"):
            finished.setdefault(update["id"], dict(update, ended=time.time()))
            update = None
        running = files + ([update] if update else []) + from_processes(finished, bool(update))
        limit = time.time() - KEEP_DONE
        for i in [i for i, j in finished.items() if j["ended"] < limit]:
            # The update's terminal may still be open and would bring it back.
            if finished[i]["kind"] != "update" or not from_update():
                del finished[i]
        done = sorted((j for j in finished.values() if j["ended"] >= limit), key=lambda j: -j["ended"])[:8]
        line = json.dumps({"jobs": running + done})
        if line != last:
            print(line, flush=True)
            last = line
        time.sleep(1 if running else 3)


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
