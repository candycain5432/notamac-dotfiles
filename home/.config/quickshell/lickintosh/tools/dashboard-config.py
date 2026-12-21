#!/usr/bin/env python3
"""Show or hide the desktop dashboard and its widgets (Settings -> Desktop & Dock).

  dashboard-config.py get         print {"enabled", "widgets", "calendar"} as JSON
  dashboard-config.py set JSON    change "enabled" and/or "widgets", e.g.
                                  '{"enabled": false}'  or  '{"widgets": {"github": false}}'

Edits ~/.config/lickintosh/dashboard.json in place, keeping every other key (such as
the private iCal link) and the file's 600 permissions. The private link is never
printed: "calendar" only says whether one is set. The dashboard watches the file,
so changes show at once.
"""
import json
import os
import sys

PATH = os.path.expanduser("~/.config/lickintosh/dashboard.json")
WIDGETS = ["clock", "workspaces", "weather", "tasks", "media", "agenda", "system", "updates", "github"]


def load():
    try:
        with open(PATH) as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def public(data):
    w = data.get("widgets") if isinstance(data.get("widgets"), dict) else {}
    return {
        "enabled": data.get("enabled") is not False,
        "widgets": {k: w.get(k) is not False for k in WIDGETS},
        "calendar": bool((data.get("icalUrl") or "").strip()),
    }


def save(data):
    text = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
    os.makedirs(os.path.dirname(PATH), exist_ok=True)
    # In place (same file, same watcher); created 600 if missing, because the
    # file may hold the private calendar link.
    fd = os.open(PATH, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(text)
    os.chmod(PATH, 0o600)


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in ("get", "set"):
        print(__doc__.strip(), file=sys.stderr)
        return 2
    data = load()
    if sys.argv[1] == "set":
        try:
            change = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
        except ValueError:
            print(json.dumps({"error": "bad JSON"}))
            return 1
        if "enabled" in change:
            data["enabled"] = bool(change["enabled"])
        if isinstance(change.get("widgets"), dict):
            w = dict(data["widgets"]) if isinstance(data.get("widgets"), dict) else {}
            for k, v in change["widgets"].items():
                if k in WIDGETS:
                    w[k] = bool(v)
            data["widgets"] = {k: w.get(k) is not False for k in WIDGETS}
        save(data)
    print(json.dumps(public(data)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
