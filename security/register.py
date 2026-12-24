"""Turn ZAP reports into the vulnerability register: one GitHub issue per finding.

    register.py <report dir> <scan name>...

New finding -> issue with severity and due date. Still there -> left alone (reopened if it
was closed). Gone from a completed scan -> labelled `awaiting-production`, still open: a
person closes it once the fix is live in production. An issue labelled `risk-accepted` is
never touched here. Informational alerts are ignored.
Prints counts only: workflow logs are readable by more people than the register.
"""
import datetime as dt
import hashlib
import json
import pathlib
import re
import subprocess
import sys

# ZAP has no "critical": a person raises a High to critical at triage.
SEVERITY = {"3": ("high", 7), "2": ("medium", 30), "1": ("low", 90)}
WAITING = "awaiting-production"
MARK = re.compile(r"<!-- vuln:([0-9a-f]{16}) scan:([a-z0-9-]+) -->")


def findings(report: dict, scan: str) -> dict[str, dict]:
    found = {}
    for site in report.get("site", []):
        for a in site.get("alerts", []):
            if a["riskcode"] not in SEVERITY or a.get("confidence") == "0":  # 0 = false positive
                continue
            key = hashlib.sha256(f"{scan}|{a.get('alertRef') or a['pluginid']}".encode()).hexdigest()[:16]
            f = found.setdefault(key, {"scan": scan, "name": a.get("alert") or a["name"], "risk": a["riskcode"],
                                       "cwe": a.get("cweid", ""), "fix": a.get("solution", ""), "where": []})
            f["risk"] = max(f["risk"], a["riskcode"])
            f["where"] += [f"{i.get('method', '')} {i.get('uri', '')}".split("?")[0] for i in a.get("instances", [])]
    return found


def body(key: str, f: dict, today: dt.date) -> str:
    sev, days = SEVERITY[f["risk"]]
    where = "\n".join(f"- `{w}`" for w in sorted(set(f["where"]))[:15])
    fix = re.sub(r"<[^>]+>", " ", f["fix"]).strip()
    return (f"**Severity:** {sev}\n**Found:** {today}\n**Fix in production by:** {today + dt.timedelta(days=days)}\n"
            f"**Scan:** {f['scan']} (UAT)\n**CWE:** {f['cwe']}\n\n**Where**\n{where}\n\n**Suggested fix**\n{fix}\n\n"
            f"Process: docs/VULNERABILITY_MANAGEMENT.md\n<!-- vuln:{key} scan:{f['scan']} -->")


def names(issue: dict) -> set[str]:
    return {x["name"] for x in issue["labels"]}


def plan(found: dict, issues: list, scans: set, today: dt.date) -> list[tuple]:
    known, actions = {}, []
    for i in issues:
        if m := MARK.search(i["body"] or ""):
            known[m[1]] = (i, m[2])
    for key, f in found.items():
        if key not in known:
            actions.append(("create", key, f"[{f['scan']}] {f['name']}", SEVERITY[f["risk"]][0], body(key, f, today)))
            continue
        i, labels = known[key][0], names(known[key][0])
        if "risk-accepted" not in labels and (i["state"] == "CLOSED" or WAITING in labels):
            actions.append(("reopen", i["number"], i["state"], WAITING in labels))
    for key, (i, scan) in known.items():
        if scan in scans and key not in found and i["state"] == "OPEN" and not names(i) & {"risk-accepted", WAITING}:
            actions.append(("fixed", i["number"]))
    return actions


def gh(*args: str, stdin: str | None = None) -> str:
    return subprocess.run(["gh", *args], input=stdin, check=True, text=True, stdout=subprocess.PIPE).stdout


def main(folder: str, scans: list[str]) -> None:
    found: dict[str, dict] = {}
    for s in scans:
        found |= findings(json.loads((pathlib.Path(folder) / f"{s}.json").read_text()), s)
    issues = json.loads(gh("issue", "list", "--label", "vulnerability", "--state", "all", "--limit", "1000",
                           "--json", "number,state,body,labels"))
    actions = plan(found, issues, set(scans), dt.datetime.now(dt.timezone.utc).date())
    for name, colour in {"vulnerability": "B60205", "sev:critical": "5C0011", "sev:high": "D93F0B",
                         "sev:medium": "FBCA04", "sev:low": "C2E0C6", "risk-accepted": "BFD4F2",
                         WAITING: "5319E7"}.items():
        gh("label", "create", name, "--color", colour, "--force")
    for a in actions:
        if a[0] == "create":
            gh("issue", "create", "--title", a[2], "--label", f"vulnerability,sev:{a[3]}", "--body-file", "-", stdin=a[4])
        elif a[0] == "reopen":
            if a[2] == "CLOSED":
                gh("issue", "reopen", str(a[1]))
            if a[3]:
                gh("issue", "edit", str(a[1]), "--remove-label", WAITING)
            gh("issue", "comment", str(a[1]), "--body", "Found again by the latest UAT scan.")
        else:
            gh("issue", "edit", str(a[1]), "--add-label", WAITING)
            gh("issue", "comment", str(a[1]), "--body", "Not found by the latest completed UAT scan. "
               "Close this once the fix is live in production.")
    print({k: sum(a[0] == k for a in actions) for k in ("create", "reopen", "fixed")})


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2:])
