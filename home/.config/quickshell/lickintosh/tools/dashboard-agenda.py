#!/usr/bin/env python3
"""Upcoming events for the lickintosh desktop dashboard (DashAgenda.qml).

Reads a calendar's private iCal address from ~/.config/lickintosh/dashboard.json
("icalUrl"; in Google Calendar: Settings -> your calendar -> "Secret address in
iCal format"), expands repeating events for the next 7 days, and prints JSON:
  {"status": "ok", "events": [{"time": "19:30", "title": "...", "day": "Today"}]}
Other statuses: "no-url", "missing-deps", "error" (with "message").
Needs: python-icalendar python-recurring-ical-events (Arch extra repo).
"""
import datetime
import json
import os
import sys
import urllib.request

CONF = os.path.expanduser("~/.config/lickintosh/dashboard.json")
CACHE = os.path.expanduser("~/.cache/lickintosh/dashboard-agenda.ics")
MAX_EVENTS = 5
DAYS_AHEAD = 7


def done(**kw):
    print(json.dumps(kw))
    sys.exit(0)


def load_url():
    try:
        with open(CONF) as f:
            return (json.load(f).get("icalUrl") or "").strip()
    except Exception:
        return ""


def fetch(url):
    """Download the calendar; fall back to the last copy when offline."""
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "lickintosh-dashboard"})
        with urllib.request.urlopen(req, timeout=20) as r:
            data = r.read()
        os.makedirs(os.path.dirname(CACHE), exist_ok=True)
        with open(CACHE, "wb") as f:
            f.write(data)
        return data
    except Exception as e:
        if os.path.exists(CACHE):
            with open(CACHE, "rb") as f:
                return f.read()
        done(status="error", message=f"Couldn't download calendar ({e.__class__.__name__})")


def as_local(value, today_tz):
    """date -> (local midnight, all_day=True); datetime -> (local datetime, False)."""
    if isinstance(value, datetime.datetime):
        if value.tzinfo is None:  # floating time: treat as local
            value = value.replace(tzinfo=today_tz)
        return value.astimezone(), False
    return datetime.datetime.combine(value, datetime.time(), tzinfo=today_tz), True


def main():
    url = load_url()
    if not url:
        done(status="no-url")
    try:
        import icalendar
        import recurring_ical_events
    except ImportError:
        done(status="missing-deps")

    data = fetch(url)
    try:
        cal = icalendar.Calendar.from_ical(data)
    except Exception:
        done(status="error", message="That link isn't an iCal calendar")

    now = datetime.datetime.now().astimezone()
    tz = now.tzinfo
    today = now.date()
    window_end = now + datetime.timedelta(days=DAYS_AHEAD)
    occurrences = recurring_ical_events.of(cal).between(now - datetime.timedelta(days=1), window_end)

    rows = []
    for ev in occurrences:
        if str(ev.get("STATUS", "")).upper() == "CANCELLED":
            continue
        start_raw = ev.get("DTSTART")
        if start_raw is None:
            continue
        start, all_day = as_local(start_raw.dt, tz)
        end_raw = ev.get("DTEND")
        if end_raw is not None:
            end, _ = as_local(end_raw.dt, tz)
        else:
            end = start + (datetime.timedelta(days=1) if all_day else datetime.timedelta(0))
        if end <= now:
            continue  # already over
        day = max(start.date(), today)  # ongoing multi-day events show as today
        delta = (day - today).days
        label = "Today" if delta == 0 else "Tomorrow" if delta == 1 else day.strftime("%A")
        rows.append({
            "sort": (day.isoformat(), 0 if all_day else 1, start.isoformat()),
            "time": "All day" if all_day else start.strftime("%H:%M"),
            "title": str(ev.get("SUMMARY", "(No title)")).strip() or "(No title)",
            "day": label,
        })

    rows.sort(key=lambda r: r["sort"])
    for r in rows:
        del r["sort"]
    done(status="ok", events=rows[:MAX_EVENTS])


if __name__ == "__main__":
    main()
