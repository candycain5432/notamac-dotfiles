#!/usr/bin/env python3
"""App transparency for Settings -> Transparency.

  transparency.py get         print the current values as JSON
  transparency.py set JSON    merge in the given values, save them, apply them now

Values are opacities from 0.30 to 1.00 (1.00 = solid):
  kitty                          kitty background; text stays solid    ~/.config/kitty/kitty.conf
  thunar                         Thunar and Nautilus (Files) background; text stays solid
                                 ~/.config/gtk-3.0/gtk.css and ~/.config/gtk-4.0/gtk.css
  zenActive, zenInactive         Zen window, focused / unfocused       Hyprland rule
  othersActive, othersInactive   every other app window                Hyprland rule
  reduce                         true = everything solid; the values above are kept

Saved in ~/.config/lickintosh/transparency.json. The Hyprland rules are written to
~/.config/hypr/hyprlua/transparency.lua (loaded by rules.lua) and applied live with
`hyprctl eval`, so no reload is needed. Running kitty windows change at once through
kitty's remote-control sockets; Thunar and Nautilus pick up the change the next time
they start.
"""
import glob
import json
import os
import re
import subprocess
import sys
import tempfile
import time

HOME = os.path.expanduser("~")
STATE = os.path.join(HOME, ".config/lickintosh/transparency.json")
KITTY_CONF = os.path.join(HOME, ".config/kitty/kitty.conf")
GTK_CSS = os.path.join(HOME, ".config/gtk-3.0/gtk.css")
GTK4_CSS = os.path.join(HOME, ".config/gtk-4.0/gtk.css")
HYPR_LUA = os.path.join(HOME, ".config/hypr/hyprlua/transparency.lua")
RULES_LUA = os.path.join(HOME, ".config/hypr/hyprlua/rules.lua")

DEFAULTS = {
    "reduce": False,
    "kitty": 0.70,
    "thunar": 0.70,
    "zenActive": 0.97,
    "zenInactive": 0.92,
    "othersActive": 1.0,
    "othersInactive": 1.0,
}
NUMBERS = [k for k in DEFAULTS if k != "reduce"]

NAUTILUS_RE = re.compile(r"(window\.nautilus-window\s*\{\s*background-color:\s*rgba\(\s*\d+\s*,\s*\d+\s*,\s*\d+\s*,\s*)([0-9.]+)(\s*\))")
THUNAR_RE = re.compile(r"(window\.thunar\s*\{\s*background-color:\s*rgba\(\s*\d+\s*,\s*\d+\s*,\s*\d+\s*,\s*)([0-9.]+)(\s*\))")
KITTY_RE = re.compile(r"^(\s*background_opacity\s+)([0-9.]+)\s*$", re.M)


def clamp(v):
    try:
        v = float(v)
    except (TypeError, ValueError):
        return None
    return round(max(0.3, min(1.0, v)), 2)


def read(path):
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return None


def write_if_changed(path, text):
    """Replace the file's contents (following symlinks) only when they differ."""
    path = os.path.realpath(path)
    if read(path) == text:
        return False
    d = os.path.dirname(path)
    fd, tmp = tempfile.mkstemp(dir=d, prefix=".tp-")
    with os.fdopen(fd, "w") as f:
        f.write(text)
    if os.path.exists(path):
        os.chmod(tmp, os.stat(path).st_mode & 0o7777)
    os.replace(tmp, path)
    return True


def detect():
    """Values as the config files have them now (first run, before any state file)."""
    s = dict(DEFAULTS)
    m = KITTY_RE.search(read(KITTY_CONF) or "")
    if m:
        s["kitty"] = clamp(m.group(2)) or s["kitty"]
    m = THUNAR_RE.search(read(GTK_CSS) or "")
    if m:
        s["thunar"] = clamp(m.group(2)) or s["thunar"]
    m = re.search(r'class\s*=\s*"\^zen\$".*?opacity\s*=\s*"([0-9.]+) override ([0-9.]+) override',
                  read(RULES_LUA) or "", re.S)
    if m:
        s["zenActive"], s["zenInactive"] = clamp(m.group(1)), clamp(m.group(2))
    return s


def load():
    try:
        with open(STATE) as f:
            saved = json.load(f)
    except (OSError, ValueError):
        return detect()
    s = dict(DEFAULTS)
    for k in NUMBERS:
        v = clamp(saved.get(k))
        if v is not None:
            s[k] = v
    s["reduce"] = bool(saved.get("reduce", False))
    return s


def save(s):
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    write_if_changed(STATE, json.dumps(s, indent=2) + "\n")


def effective(s):
    return {k: (1.0 if s["reduce"] else s[k]) for k in NUMBERS}


def apply_kitty(v, errors):
    text = read(KITTY_CONF)
    if text is not None:
        line = "%.2f" % v
        if KITTY_RE.search(text):
            text = KITTY_RE.sub(lambda m: m.group(1) + line, text, count=1)
        else:
            text = text.rstrip("\n") + "\n\nbackground_opacity " + line + "\n"
        write_if_changed(KITTY_CONF, text)
    # Every running kitty listens on kitty.sock-<pid> (listen_on in kitty.conf).
    run = os.environ.get("XDG_RUNTIME_DIR", "/run/user/%d" % os.getuid())
    procs = []
    for sock in glob.glob(os.path.join(run, "kitty.sock-*")):
        pid = sock.rsplit("-", 1)[-1]
        if not pid.isdigit() or not os.path.exists("/proc/" + pid):
            continue
        try:
            procs.append(subprocess.Popen(
                ["kitten", "@", "--to", "unix:" + sock, "set-background-opacity", "--all", "%.2f" % v],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))
        except OSError as e:
            errors.append("kitty: %s" % e)
            break
    for p in procs:
        try:
            p.wait(timeout=3)
        except subprocess.TimeoutExpired:
            p.kill()


def apply_thunar(v, errors):
    text = read(GTK_CSS)
    if text is None or not THUNAR_RE.search(text):
        errors.append("Thunar: no window.thunar background in gtk.css")
        return
    write_if_changed(GTK_CSS, THUNAR_RE.sub(lambda m: m.group(1) + "%.2f" % v + m.group(3), text, count=1))
    # Nautilus is styled to match Thunar (gtk-4.0/gtk.css); skipped quietly if that block is gone.
    text = read(GTK4_CSS)
    if text is not None and NAUTILUS_RE.search(text):
        write_if_changed(GTK4_CSS, NAUTILUS_RE.sub(lambda m: m.group(1) + "%.2f" % v + m.group(3), text, count=1))


def hypr_lua(e):
    lines = [
        "-- Written by Settings -> Transparency (lickintosh tools/transparency.py).",
        "-- Change the values there: this file is rewritten on every change.",
        "-- Loaded by rules.lua, and run again live with hyprctl eval (with a new tag,",
        "-- because rule names must be unique); the previous rules are switched off first.",
        'local tag = _G.lickintosh_tp_tag or ""',
        "for _, r in ipairs(_G.lickintosh_tp or {}) do pcall(function() r:set_enabled(false) end) end",
        "_G.lickintosh_tp = {}",
        "",
        "local function opacity(id, class, focused, unfocused)",
        "    table.insert(_G.lickintosh_tp, hl.window_rule({",
        '        name = "lickintosh-tp-" .. id .. tag,',
        "        match = { class = class },",
        '        opacity = focused .. " override " .. unfocused .. " override 1.0 override",',
        "    }))",
        "end",
        "",
    ]
    if e["othersActive"] < 1.0 or e["othersInactive"] < 1.0:
        lines += [
            "-- Every other app; full-screen windows stay solid. Later rules win, so",
            "-- kitty and Thunar (which make only their background see-through) are put back.",
            'opacity("others", ".*", "%.2f", "%.2f")' % (e["othersActive"], e["othersInactive"]),
            'opacity("kitty", "^kitty$", "1.00", "1.00")',
            'opacity("thunar", "^[Tt]hunar$", "1.00", "1.00")',
        ]
    lines.append('opacity("zen", "^zen$", "%.2f", "%.2f")' % (e["zenActive"], e["zenInactive"]))
    return "\n".join(lines) + "\n"


def apply_hypr(e, errors, live=True):
    write_if_changed(HYPR_LUA, hypr_lua(e))
    if not live or not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return
    code = '_G.lickintosh_tp_tag = "-%d"; dofile(%s)' % (time.time() * 1000, json.dumps(HYPR_LUA))
    try:
        out = subprocess.run(["hyprctl", "eval", code], capture_output=True, text=True, timeout=5)
        msg = (out.stdout + out.stderr).strip()
        if msg and msg != "ok":
            errors.append("Hyprland: " + msg)
    except (OSError, subprocess.TimeoutExpired) as ex:
        errors.append("Hyprland: %s" % ex)


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in ("get", "set", "apply"):
        print(__doc__.strip(), file=sys.stderr)
        return 2
    s = load()
    errors = []
    if sys.argv[1] == "get":
        print(json.dumps(s))
        return 0
    old = effective(s)
    if sys.argv[1] == "set":
        try:
            new = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
        except ValueError:
            print(json.dumps({"error": "bad JSON"}))
            return 1
        for k in NUMBERS:
            if k in new and clamp(new[k]) is not None:
                s[k] = clamp(new[k])
        if "reduce" in new:
            s["reduce"] = bool(new["reduce"])
        save(s)
    e = effective(s)
    full = sys.argv[1] == "apply"
    if full or e["kitty"] != old["kitty"]:
        apply_kitty(e["kitty"], errors)
    if full or e["thunar"] != old["thunar"]:
        apply_thunar(e["thunar"], errors)
    hypr_keys = ("zenActive", "zenInactive", "othersActive", "othersInactive")
    if full or any(e[k] != old[k] for k in hypr_keys) or not os.path.exists(HYPR_LUA):
        apply_hypr(e, errors)
    out = dict(s)
    if errors:
        out["error"] = "; ".join(errors)
    print(json.dumps(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
