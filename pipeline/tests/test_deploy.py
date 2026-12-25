"""deploy.py from start to finish, with stand-ins for the four services it talks to.

    python3 -m unittest discover -s pipeline/tests
"""
import contextlib
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import deploy  # noqa: E402

COMMIT = "c" * 40
FILES = f"ghcr.io/ficium001/sample-files@sha256:{'f' * 64}"
OLD, NEW = (f"ghcr.io/ficium001/sample@sha256:{x * 64}" for x in "ab")
KEYS = {"RAILWAY_TOKEN": "rw", "GHCR_READ_TOKEN": "gh", "CLOUDFLARE_API_TOKEN": "cf", "SAMPLE_DB_URL": "postgres://db"}
RECIPE = {
    "component": "sample",
    "services": ["sample-api"],
    "databases": [{"name": "sample", "key": "SAMPLE_DB_URL", "env": "DB_URL",
                   "run": ['echo "{\\"tool\\": \\"migrate\\", \\"url\\": \\"$DB_URL\\", \\"env\\": \\"$(env | cut -d= -f1 | xargs)\\"}" >> "$HOME/calls.log"']}],
    "sites": [{"name": "pages", "prepare": 'echo "pages for $TARGET" > dist/index.html',
               "worker": {"uat": "uat", "production": "prd"}}],
}


class Deploying(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.home = Path(folder.name)
        (self.home / "build" / "deploy").mkdir(parents=True)
        (self.home / "build" / "dist").mkdir()
        self.recipe(RECIPE)
        self.railway(running=OLD)
        self.addCleanup(os.environ.update, dict(os.environ))
        os.environ.update(KEYS, HOME=str(self.home), PATH=f"{HERE / 'stand_ins'}:{os.environ['PATH']}")
        deploy.PAUSE, deploy.SETTLE, deploy.SILENCE, deploy.PATIENCE = 0, 0.5, 2, 4

    def recipe(self, recipe):
        (self.home / "build" / "deploy" / "pipeline.json").write_text(json.dumps(recipe))

    def railway(self, running, unhealthy=(), earlier=()):
        """What Railway holds: the version running now, after the earlier ones."""
        meta = {"image": running} if running else {"repo": "Ficium001/sample", "branch": "main"}
        found = [{"id": f"d{i}", "createdAt": f"2025-01-01T00:00:{i:02d}Z", "status": "REMOVED", "meta": {"image": image}}
                 for i, image in enumerate(earlier)]
        found.append({"id": f"d{len(found)}", "createdAt": f"2025-01-01T00:00:{len(found):02d}Z", "status": "SUCCESS", "meta": meta})
        (self.home / "state.json").write_text(json.dumps({
            "source": {"sample-api": running}, "unhealthy": list(unhealthy), "pending": [], "delay": 2,
            "deployments": {"sample-api": found[::-1]}}))

    def go(self, environment="uat", component="sample", files=FILES, server=NEW):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = deploy.main(["--environment", environment, "--component", component, "--commit", COMMIT,
                                "--files", files, "--server", server])
        return code, out.getvalue()

    def calls(self, tool=None):
        log = self.home / "calls.log"
        found = [json.loads(line) for line in log.read_text().splitlines()] if log.exists() else []
        return [c for c in found if tool in (None, c["tool"])]

    def applied(self):
        return [c["image"] for c in self.calls("railway") if c["args"][:2] == ["config", "apply"]]

    def test_everything_in_order(self):
        code, out = self.go()
        self.assertEqual(code, 0, out)
        order = [c["tool"] for c in self.calls() if c["tool"] != "railway" or c["args"][0] == "config"]
        self.assertEqual(order, ["cosign", "cosign", "docker", "docker", "docker", "docker", "migrate", "railway", "wrangler"])
        self.assertEqual(self.applied(), [NEW])
        self.assertEqual(self.calls("wrangler")[0]["args"], ["deploy", "--env", "uat"])
        self.assertEqual(self.calls("wrangler")[0]["page"], "pages for uat\n")

    def test_production_is_the_same_with_its_own_names(self):
        code, out = self.go(environment="production")
        self.assertEqual(code, 0, out)
        self.assertEqual(self.calls("wrangler")[0]["args"], ["deploy", "--env", "prd"])

    def test_the_signature_names_our_builder_this_repository_main_and_this_commit(self):
        self.go()
        for call in self.calls("cosign"):
            args = dict(zip(call["args"][2::2], call["args"][3::2]))
            self.assertEqual(args["--certificate-identity"],
                             "https://github.com/Ficium001/ficium-infra/.github/workflows/build.yml@refs/heads/main")
            self.assertEqual(args["--certificate-github-workflow-repository"], "Ficium001/sample")
            self.assertEqual(args["--certificate-github-workflow-ref"], "refs/heads/main")
            self.assertEqual(args["--certificate-github-workflow-sha"], COMMIT)

    def test_a_build_that_is_not_ours_goes_nowhere(self):
        (self.home / "forged").touch()
        code, _ = self.go()
        self.assertEqual(code, 1)
        self.assertEqual({c["tool"] for c in self.calls()}, {"cosign"})

    def test_only_a_digest_of_this_component_is_accepted(self):
        for server in ("ghcr.io/ficium001/sample:latest", NEW.replace("sample", "other"), NEW.replace("ficium001", "someone"),
                       NEW.replace("ghcr.io", "docker.io")):
            code, out = self.go(server=server)
            self.assertEqual(code, 1)
            self.assertIn("not a build of sample", out)
        self.assertEqual(self.calls(), [])

    def test_a_build_of_something_else_is_refused(self):
        self.recipe({**RECIPE, "component": "other"})
        code, out = self.go()
        self.assertEqual(code, 1)
        self.assertIn("this build is of other", out)
        self.assertEqual(self.applied(), [])

    def test_a_missing_key_is_named_before_anything_changes(self):
        del os.environ["SAMPLE_DB_URL"], os.environ["RAILWAY_TOKEN"]
        code, out = self.go()
        self.assertEqual(code, 1)
        self.assertIn("not set for uat: SAMPLE_DB_URL, RAILWAY_TOKEN", out)
        self.assertEqual([c["tool"] for c in self.calls() if c["tool"] in ("migrate", "railway", "wrangler")], [])

    def test_a_failed_migration_leaves_the_old_version_running(self):
        self.recipe({**RECIPE, "databases": [{**RECIPE["databases"][0], "run": ["false", "touch $HOME/second"]}]})
        code, _ = self.go()
        self.assertEqual(code, 1)
        self.assertFalse((self.home / "second").exists())
        self.assertEqual((self.applied(), self.calls("wrangler")), ([], []))

    def test_an_unhealthy_version_is_put_back_and_the_pages_do_not_change(self):
        self.railway(running=OLD, unhealthy=[NEW])
        code, out = self.go()
        self.assertEqual(code, 1)
        self.assertEqual(self.applied(), [NEW, OLD])
        self.assertIn("The previous version is back", out)
        self.assertEqual(self.calls("wrangler"), [])

    def test_a_previous_version_that_does_not_come_back_is_said_out_loud(self):
        self.railway(running=OLD, unhealthy=[NEW, OLD])
        code, out = self.go()
        self.assertEqual(code, 1)
        self.assertIn("the previous version could not be put back", out)
        self.assertNotIn("The previous version is back", out)

    def test_the_first_switch_from_railways_own_build_has_nothing_to_put_back(self):
        self.railway(running=None, unhealthy=[NEW])
        code, out = self.go()
        self.assertEqual(code, 1)
        self.assertEqual(self.applied(), [NEW])
        self.assertIn("no one earlier build of ours to put back", out)

    def test_going_back_to_an_earlier_build_does_not_mistake_its_old_deployment_for_a_failure(self):
        self.railway(running=OLD, earlier=[NEW])
        code, out = self.go()
        self.assertEqual(code, 0, out)
        self.assertIn("sample-api: success", out)

    def test_the_build_already_running_is_fine(self):
        self.railway(running=NEW, earlier=[OLD])
        code, out = self.go()
        self.assertEqual(code, 0, out)
        self.assertIn("already running this build", out)

    def test_a_stumble_of_railways_api_does_not_undo_a_good_deployment(self):
        state = json.loads((self.home / "state.json").read_text())
        (self.home / "state.json").write_text(json.dumps({**state, "stumbles": 5}))
        code, out = self.go()
        self.assertEqual(code, 0, out)
        self.assertEqual(self.applied(), [NEW])

    def test_a_component_can_be_only_a_site(self):
        self.recipe({"component": "sample", "sites": RECIPE["sites"]})
        code, out = self.go(server="")
        self.assertEqual(code, 0, out)
        self.assertEqual({c["tool"] for c in self.calls()}, {"cosign", "docker", "wrangler"})
        self.assertEqual(self.go()[0], 1)  # a server the recipe knows nothing about

    def test_railway_gets_the_registry_password_with_every_deployment(self):
        users = lambda: [c["registry_user"] for c in self.calls("railway") if c["args"][0] == "config"]
        self.railway(running=None)
        self.go()
        self.assertEqual(users(), ["Ficium001"])
        self.go(server=OLD)
        self.assertEqual(users(), ["Ficium001", "*****"])

    def test_each_step_sees_only_its_own_key(self):
        self.go()
        seen = {}
        for call in self.calls():
            seen.setdefault(call["tool"], set()).update(k for k in KEYS if k in call["env"])
        self.assertEqual(seen, {"cosign": set(), "docker": set(), "migrate": set(), "wrangler": {"CLOUDFLARE_API_TOKEN"},
                                "railway": {"RAILWAY_TOKEN", "GHCR_READ_TOKEN"}})
        self.assertEqual(self.calls("migrate")[0]["url"], KEYS["SAMPLE_DB_URL"])


@unittest.skipUnless((HERE.parent / "node_modules").is_dir(), "npm ci in pipeline/ first")
class RailwaySettings(unittest.TestCase):
    """railway.ts, evaluated the way Railway's tool does it."""

    def evaluate(self, **env):
        script = ("const m = await import(process.argv[1]); const p = await m.default({});"
                  "console.log(JSON.stringify({ partial: m.partial, project: p }))")
        return subprocess.run(["node", "--experimental-strip-types", "--no-warnings", "--input-type=module", "-e", script,
                               str(HERE.parent / "railway" / "railway.ts")], capture_output=True, text=True,
                              env={"PATH": os.environ["PATH"], "REGISTRY_USER": "u", "GHCR_READ_TOKEN": "gh", "IMAGE": NEW, **env})

    def test_uat(self):
        done = self.evaluate(TARGET="uat", COMPONENT="ficium-admin")
        self.assertEqual(done.returncode, 0, done.stderr)
        got = json.loads(done.stdout)
        self.assertEqual(got["partial"], "ficium-admin")
        self.assertEqual(got["project"]["variables"], {"managed": False})
        self.assertEqual([r["name"] for r in got["project"]["resources"]], ["admin-app-api", "admin-portal-api"])
        for server in got["project"]["resources"]:
            self.assertEqual(server["source"]["image"], NEW)
            self.assertEqual(server["deploy"]["healthcheckPath"], "/healthz")
            self.assertEqual(server["deploy"]["registryCredentials"], {"username": "u", "password": "gh"})

    def test_every_component_with_a_server_can_be_deployed(self):
        health = {}
        for component in ("ficium-admin", "ficium", "ficium-portal-api", "ficium-identity"):
            done = self.evaluate(TARGET="uat", COMPONENT=component)
            self.assertEqual(done.returncode, 0, done.stderr)
            for server in json.loads(done.stdout)["project"]["resources"]:
                health[server["name"]] = (server["deploy"]["healthcheckPath"], server["deploy"]["healthcheckTimeout"])
        self.assertEqual(health, {
            "admin-app-api": ("/healthz", 30), "admin-portal-api": ("/healthz", 30), "ficium-api": ("/healthz", 30),
            "ficium-portal-api": ("/health", 30), "ficium-identity": ("/health/ready", 180)})

    def test_production_is_refused_until_it_has_a_project(self):
        done = self.evaluate(TARGET="production", COMPONENT="ficium-admin")
        self.assertNotEqual(done.returncode, 0)
        self.assertIn("production has no Railway project yet", done.stderr)

    def test_an_unknown_component_is_refused(self):
        done = self.evaluate(TARGET="uat", COMPONENT="nope")
        self.assertIn("nope has no servers", done.stderr)


if __name__ == "__main__":
    unittest.main()
