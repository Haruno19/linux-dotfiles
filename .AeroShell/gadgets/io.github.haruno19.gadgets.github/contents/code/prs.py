#!/usr/bin/env python3
"""Open pull requests for the GitHub sidebar gadget, through the `gh` CLI
(already signed in; nothing is stored here). Read-only.

Prints one JSON object:
  {"ok": true, "mine": N, "review": M, "items": [
      {"kind": "review"|"mine", "title", "url", "repo", "number",
       "draft", "checks": "SUCCESS"|"FAILURE"|"ERROR"|"PENDING"|"EXPECTED"|null,
       "decision": "APPROVED"|"CHANGES_REQUESTED"|"REVIEW_REQUIRED"|null,
       "author"}, ...]}       review requests first, then your own, newest first
  {"ok": false, "error": "short message"}
"""
import json
import subprocess
import sys

LIMIT = 5
PR = """... on PullRequest {
  title url number isDraft reviewDecision
  repository { name }
  author { login }
  commits(last: 1) { nodes { commit { statusCheckRollup { state } } } }
}"""
QUERY = """query {
  review: search(query: "is:open is:pr review-requested:@me archived:false sort:updated-desc", type: ISSUE, first: %d) { issueCount nodes { %s } }
  mine: search(query: "is:open is:pr author:@me archived:false sort:updated-desc", type: ISSUE, first: %d) { issueCount nodes { %s } }
}""" % (LIMIT, PR, LIMIT, PR)


def out(obj):
    print(json.dumps(obj))
    sys.exit(0)


try:
    p = subprocess.run(["gh", "api", "graphql", "-f", "query=" + QUERY],
                       capture_output=True, text=True, timeout=30)
except FileNotFoundError:
    out({"ok": False, "error": "gh is not installed"})
except subprocess.TimeoutExpired:
    out({"ok": False, "error": "Offline"})

if p.returncode != 0:
    err = p.stderr.lower()
    if "auth" in err or "login" in err or "401" in err:
        out({"ok": False, "error": "Not signed in (gh auth login)"})
    out({"ok": False, "error": "Offline"})

data = json.loads(p.stdout).get("data", {})
items = []
for kind in ("review", "mine"):
    for n in (data.get(kind) or {}).get("nodes", []):
        if not n:
            continue
        commits = (n.get("commits") or {}).get("nodes") or [{}]
        rollup = ((commits[-1] or {}).get("commit") or {}).get("statusCheckRollup")
        items.append({
            "kind": kind,
            "title": n["title"].strip(),
            "url": n["url"],
            "repo": n["repository"]["name"],
            "number": n["number"],
            "draft": n.get("isDraft", False),
            "checks": rollup and rollup.get("state"),
            "decision": n.get("reviewDecision"),
            "author": (n.get("author") or {}).get("login", ""),
        })

out({"ok": True,
     "review": (data.get("review") or {}).get("issueCount", 0),
     "mine": (data.get("mine") or {}).get("issueCount", 0),
     "items": items[:LIMIT]})
