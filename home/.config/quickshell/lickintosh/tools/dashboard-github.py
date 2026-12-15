#!/usr/bin/env python3
"""GitHub stats for the lickintosh desktop dashboard (DashGithub.qml).

Uses the gh CLI's existing login, so no token is stored here. Writes the result
to ~/.cache/lickintosh/dashboard-github.json, which the widget watches. On
failure the previous data is kept and an "error" field is added.
"""
import datetime
import json
import os
import subprocess
import sys
import time

CACHE = os.path.expanduser("~/.cache/lickintosh/dashboard-github.json")
WEEKS = 16
LEVELS = {"NONE": 0, "FIRST_QUARTILE": 1, "SECOND_QUARTILE": 2,
          "THIRD_QUARTILE": 3, "FOURTH_QUARTILE": 4}

QUERY = """
query($login: String!) {
  user(login: $login) {
    followers { totalCount }
    repositories(ownerAffiliations: OWNER, isFork: false, first: 100) {
      totalCount
      nodes { stargazerCount }
    }
    contributionsCollection {
      totalCommitContributions
      totalPullRequestContributions
      totalIssueContributions
      contributionCalendar {
        totalContributions
        weeks { contributionDays { date contributionCount contributionLevel } }
      }
    }
  }
}
"""


def gh(*args):
    r = subprocess.run(["gh", *args], capture_output=True, text=True, timeout=40)
    if r.returncode != 0:
        raise RuntimeError((r.stderr or "gh failed").strip().splitlines()[-1])
    return json.loads(r.stdout)


def streaks(days):
    """Longest run of days with contributions, and the run ending today/yesterday."""
    longest = run = 0
    for d in days:
        run = run + 1 if d["contributionCount"] > 0 else 0
        longest = max(longest, run)
    current = 0
    tail = list(reversed(days))
    if tail and tail[0]["contributionCount"] == 0:
        tail = tail[1:]  # today may simply not have a commit yet
    for d in tail:
        if d["contributionCount"] == 0:
            break
        current += 1
    return longest, current


def recent_commits(login):
    out = []
    try:
        res = gh("api", "-H", "Accept: application/vnd.github+json",
                 f"search/commits?q=author:{login}&sort=author-date&order=desc&per_page=6")
        for it in res.get("items", []):
            msg = (it.get("commit", {}).get("message") or "").splitlines()[0]
            out.append({
                "repo": it.get("repository", {}).get("name", ""),
                "message": msg,
                "date": it.get("commit", {}).get("author", {}).get("date", ""),
            })
    except Exception:
        pass
    return out[:3]


def main():
    try:
        with open(CACHE) as f:
            old = json.load(f)
    except Exception:
        old = {}

    try:
        login = gh("api", "user")["login"]
        data = gh("api", "graphql", "-f", "query=" + QUERY, "-f", "login=" + login)["data"]["user"]
        cc = data["contributionsCollection"]
        cal = cc["contributionCalendar"]
        days = [d for w in cal["weeks"] for d in w["contributionDays"]]
        longest, current = streaks(days)
        weeks = [[LEVELS.get(d["contributionLevel"], 0) for d in w["contributionDays"]]
                 for w in cal["weeks"][-WEEKS:]]
        result = {
            "login": login,
            "totalYear": cal["totalContributions"],
            "longestStreak": longest,
            "currentStreak": current,
            "repos": data["repositories"]["totalCount"],
            "stars": sum(n["stargazerCount"] for n in data["repositories"]["nodes"]),
            "followers": data["followers"]["totalCount"],
            "commits": cc["totalCommitContributions"],
            "prs": cc["totalPullRequestContributions"],
            "issues": cc["totalIssueContributions"],
            "weeks": weeks,
            "recent": recent_commits(login),
            "syncedAt": int(time.time()),
        }
    except Exception as e:  # keep showing the last good data
        result = dict(old)
        result["error"] = str(e)[:200]

    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    tmp = CACHE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(result, f)
    os.replace(tmp, CACHE)
    print(json.dumps(result))


if __name__ == "__main__":
    sys.exit(main())
