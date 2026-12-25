#!/usr/bin/env python3
"""What production runs is written in releases/production.json: for each component, a commit and its builds.

    release.py prepare   point it at the newest build of each component that passed UAT
    release.py plan      what to deploy, as JSON for release.yml; refuses a build UAT never passed

"Passed UAT" is a successful run of deploy.yml on main, which deployed the build and then checked UAT; the run
keeps the build it was given. A build that an earlier successful release put on production may always come back.
The plan compares with the last successful release, so what a failed one left undone is done by the next.
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
from collections.abc import Iterator
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RELEASE = "releases/production.json"
# Who answers calls goes before who makes them.
ORDER = ["ficium-identity", "ficium-portal-api", "ficium", "ficium-portal", "ficium-admin"]
Build = dict[str, str]


class ReleaseError(Exception):
    pass


def out(*args: str) -> str:
    done = subprocess.run(args, cwd=ROOT, capture_output=True, text=True)
    if done.returncode:
        raise ReleaseError(f"{' '.join(args[:3])}: {done.stderr.strip()[-400:]}")
    return done.stdout


def successful(workflow: str) -> list[dict]:
    """Its successful runs on main, newest first."""
    return json.loads(out("gh", "run", "list", "--workflow", workflow, "--branch", "main", "--status", "success",
                          "--limit", "300", "--json", "databaseId,displayTitle,headSha"))


def passed(component: str) -> Iterator[Build]:
    """Builds of this component that passed UAT, newest first."""
    for run in successful("deploy.yml"):
        if run["displayTitle"].split(" ")[0] != component:
            continue
        with tempfile.TemporaryDirectory() as folder:
            try:
                out("gh", "run", "download", str(run["databaseId"]), "--name", "build", "--dir", folder)
            except ReleaseError:
                continue  # older than 90 days
            build = json.loads((Path(folder) / "build.json").read_text())
        if build.pop("component") == component:
            yield build


def releases() -> Iterator[dict[str, Build]]:
    """What each successful release put on production, newest first."""
    for run in successful("release.yml"):
        yield json.loads(out("git", "show", f"{run['headSha']}:{RELEASE}"))


def prepare() -> None:
    release = json.loads((ROOT / RELEASE).read_text())
    for component in ORDER:
        newest = next(passed(component), None)
        if newest:
            release[component] = newest
    (ROOT / RELEASE).write_text(json.dumps({c: release[c] for c in ORDER if c in release}, indent=2) + "\n")


def plan() -> list[dict[str, str]]:
    done = list(releases())
    before, now = done[0] if done else {}, json.loads((ROOT / RELEASE).read_text())
    unknown = set(now) - set(ORDER)
    if unknown:
        raise ReleaseError(f"not components: {', '.join(sorted(unknown))}")
    changed = []
    for component in ORDER:
        build = now.get(component)
        if build is None or build == before.get(component):
            continue
        if set(build) != {"commit", "files", "server"}:
            raise ReleaseError(f"{component}: an entry has a commit, files and server")
        if not any(r.get(component) == build for r in done) and build not in passed(component):
            raise ReleaseError(f"{component} {build['commit'][:7]} has not passed UAT")
        changed.append({"component": component, **build})
    return changed


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("prepare")
    sub.add_parser("plan")
    a = ap.parse_args(argv)
    try:
        if a.cmd == "prepare":
            prepare()
        else:
            print(json.dumps(plan()))
    except ReleaseError as why:
        print(f"::error title=No release::{why}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
