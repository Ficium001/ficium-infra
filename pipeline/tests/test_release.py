"""release.py against a real git history and a stand-in for GitHub's runs."""
import contextlib
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import release  # noqa: E402

GH = '''#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
runs = json.loads(Path(os.environ["RUNS"]).read_text())
a = sys.argv[1:]
if a[:2] == ["run", "list"]:
    print(json.dumps(runs[a[a.index("--workflow") + 1]]))
else:
    run = next(r for r in runs["deploy.yml"] if str(r["databaseId"]) == a[2])
    if not run["build"]: sys.exit("expired")
    (Path(a[a.index("--dir") + 1]) / "build.json").write_text(json.dumps(run["build"]))
'''


def build(n: int) -> dict:
    return {"commit": f"{n}" * 40, "files": f"files@{n}", "server": f"server@{n}"}


class Releasing(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name) / "repo"
        (self.root / "releases").mkdir(parents=True)
        gh = Path(folder.name) / "bin" / "gh"
        gh.parent.mkdir()
        gh.write_text(GH)
        gh.chmod(0o755)
        self.runs = Path(folder.name) / "runs.json"
        self.addCleanup(os.environ.update, dict(os.environ))
        self.addCleanup(setattr, release, "ROOT", release.ROOT)
        os.environ.update(PATH=f"{gh.parent}:{os.environ['PATH']}", RUNS=str(self.runs))
        release.ROOT = self.root
        self.git("init", "-q", "-b", "main")
        self.deployed, self.released = [], []
        self.write({})

    def git(self, *args):
        return subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false", *args],
                              cwd=self.root, check=True, capture_output=True, text=True).stdout.strip()

    def write(self, entries, released=False):
        (self.root / release.RELEASE).write_text(json.dumps(entries))
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", "x")
        if released:
            self.released.insert(0, {"databaseId": 0, "displayTitle": "x", "headSha": self.git("rev-parse", "HEAD")})
        self.save()

    def uat(self, component, n, kept=True):
        self.deployed.insert(0, {"databaseId": len(self.deployed) + 1, "displayTitle": f"{component} {build(n)['commit']}",
                                 "headSha": "x", "build": {"component": component, **build(n)} if kept else None})
        self.save()

    def save(self):
        self.runs.write_text(json.dumps({"deploy.yml": self.deployed, "release.yml": self.released}))

    def plan(self):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = release.main(["plan"])
        return [(b["component"], b["commit"][0]) for b in json.loads(out.getvalue())] if code == 0 else err.getvalue()

    def test_prepare_takes_the_newest_build_of_each_component(self):
        self.uat("ficium-admin", 1), self.uat("ficium", 2), self.uat("ficium-admin", 3)
        release.main(["prepare"])
        self.assertEqual(json.loads((self.root / release.RELEASE).read_text()), {"ficium": build(2), "ficium-admin": build(3)})

    def test_only_what_changed_is_deployed_and_the_answering_side_goes_first(self):
        self.uat("ficium", 1), self.uat("ficium-portal-api", 2), self.uat("ficium-admin", 3)
        self.write({"ficium": build(1)}, released=True)
        self.write({"ficium-admin": build(3), "ficium": build(1), "ficium-portal-api": build(2)})
        self.assertEqual(self.plan(), [("ficium-portal-api", "2"), ("ficium-admin", "3")])

    def test_a_build_that_never_passed_uat_is_refused(self):
        self.uat("ficium", 1)
        self.write({"ficium": build(2)})
        self.assertIn("ficium 2222222 has not passed UAT", self.plan())
        self.write({"ficium": {**build(1), "server": "server@9"}})
        self.assertIn("has not passed UAT", self.plan())

    def test_another_components_build_is_refused(self):
        self.uat("ficium-admin", 1)
        self.write({"ficium": build(1)})
        self.assertIn("has not passed UAT", self.plan())

    def test_going_back_works_after_githubs_90_days(self):
        self.uat("ficium", 1, kept=False), self.uat("ficium", 2)
        self.write({"ficium": build(1)}, released=True)
        self.write({"ficium": build(2)}, released=True)
        self.write({"ficium": build(1)})
        self.assertEqual(self.plan(), [("ficium", "1")])

    def test_what_a_failed_release_left_undone_is_in_the_next(self):
        self.uat("ficium", 1), self.uat("ficium-portal", 2)
        self.write({"ficium": build(1)})  # failed: not among the successful runs
        self.write({"ficium": build(1), "ficium-portal": build(2)})
        self.assertEqual(self.plan(), [("ficium", "1"), ("ficium-portal", "2")])

    def test_a_refused_build_does_not_become_acceptable_by_staying(self):
        self.write({"ficium": build(5)})
        self.write({"ficium": build(5)})
        self.assertIn("has not passed UAT", self.plan())

    def test_a_typing_mistake_is_refused(self):
        self.write({"ficum": build(1)})
        self.assertIn("not components: ficum", self.plan())


if __name__ == "__main__":
    unittest.main()
