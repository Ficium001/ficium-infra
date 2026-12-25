#!/usr/bin/env python3
"""Deploys one component to one environment. Every deployment is this script: UAT's today,
production's once UAT has proven it. Only the environment's keys differ.

    pipeline/deploy.py --environment uat --component ficium-admin --commit <sha> \\
        --files  ghcr.io/ficium001/ficium-admin-files@sha256:... \\
        --server ghcr.io/ficium001/ficium-admin@sha256:...

In order, stopping at the first failure:
  check     both builds were made by build.yml, from this commit on main; no key is missing
  database  the component's own migration runner, before any new code runs
  servers   the new image on Railway; the old one serves until the new one is healthy, and is
            put back if it never is
  sites     the pages, on Cloudflare

What a component needs is in its own deploy/pipeline.json, which travels with the build, so the
recipe that worked in UAT is the recipe production gets. docs/PIPELINE.md explains the file.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
REGISTRY = "ghcr.io/ficium001"
OWNER = "Ficium001"
BUILDER = f"https://github.com/{OWNER}/ficium-infra/.github/workflows/build.yml@refs/heads/main"
ENVIRONMENTS = ("uat", "production")
HEALTHY = "SUCCESS"
FAILED = {"FAILED", "CRASHED", "REMOVED", "SKIPPED"}
PATIENCE = 600  # seconds a new version has to become healthy
SETTLE = 30  # seconds Railway has to start a deployment, before "nothing changed" is believed
SILENCE = 60  # seconds Railway's API may fail to answer
PAUSE = 5  # seconds between looks
KEEP = "*****"  # to Railway: leave the registry's user name as it is, and set the password

# Every child process starts from these alone; a key is handed only to the step that needs it.
SAFE_ENV = ("PATH", "HOME", "LANG", "TMPDIR", "RUNNER_TEMP", "CI")


class DeployError(Exception):
    """A reason to stop, written for the person reading the run."""


def say(text: str) -> None:
    print(text, flush=True)


def child_env(**extra: str) -> dict[str, str]:
    return {k: os.environ[k] for k in SAFE_ENV if k in os.environ} | extra


def run(args: list[str], *, env: dict[str, str] | None = None, cwd: Path | None = None) -> None:
    """Runs a command, its output going to the log."""
    code = subprocess.run(args, env=env or child_env(), cwd=cwd, stdin=subprocess.DEVNULL).returncode
    if code:
        raise DeployError(f"`{' '.join(args[:3])}` failed (exit {code}); see above")


def read(args: list[str], *, env: dict[str, str] | None = None) -> str:
    """Runs a command and returns what it printed."""
    done = subprocess.run(args, env=env or child_env(), stdin=subprocess.DEVNULL, capture_output=True, text=True)
    if done.returncode:
        raise DeployError(f"`{' '.join(args[:3])}` failed: {(done.stderr or done.stdout).strip()[-600:]}")
    return done.stdout


# ------------------------------------------------------------------ check ---

def check_reference(image: str, component: str, suffix: str = "") -> None:
    if not re.fullmatch(rf"{re.escape(REGISTRY)}/{re.escape(component + suffix)}@sha256:[0-9a-f]{{64}}", image):
        raise DeployError(f"not a build of {component}: {image}")


def check_signature(image: str, component: str, commit: str) -> None:
    """The build must be signed by build.yml, running for this commit on this component's main."""
    read([
        "cosign", "verify", image,
        "--certificate-oidc-issuer", "https://token.actions.githubusercontent.com",
        "--certificate-identity", BUILDER,
        "--certificate-github-workflow-repository", f"{OWNER}/{component}",
        "--certificate-github-workflow-ref", "refs/heads/main",
        "--certificate-github-workflow-sha", commit,
    ])


def fetch(files: str, into: Path) -> None:
    """Unpacks the build's files (pages, migrations, recipe)."""
    run(["docker", "pull", "--quiet", files])
    container = read(["docker", "create", files, "none"]).strip()
    try:
        run(["docker", "cp", "--quiet", f"{container}:/.", str(into)])
    finally:
        read(["docker", "rm", container])


def load_recipe(files: Path, component: str) -> dict:
    path = files / "deploy" / "pipeline.json"
    if not path.is_file():
        raise DeployError("the build has no deploy/pipeline.json")
    recipe = json.loads(path.read_text())
    if recipe.get("component") != component:
        raise DeployError(f"this build is of {recipe.get('component')}, not {component}")
    return recipe


def needed_keys(recipe: dict, server: str | None) -> list[str]:
    keys = [d["key"] for d in recipe.get("databases", [])]
    if server:
        keys += ["RAILWAY_TOKEN", "GHCR_READ_TOKEN"]
    if recipe.get("sites"):
        keys.append("CLOUDFLARE_API_TOKEN")
    return keys


def check_keys(keys: list[str], environment: str) -> None:
    missing = [k for k in keys if not os.environ.get(k)]
    if missing:
        raise DeployError(f"not set for {environment}: {', '.join(missing)} (docs/PIPELINE.md, Keys)")


# --------------------------------------------------------------- database ---

def migrate(recipe: dict, files: Path) -> None:
    for database in recipe.get("databases", []):
        say(f"\nDatabase: {database['name']}")
        for command in database["run"]:
            run(["bash", "-euo", "pipefail", "-c", command], cwd=files,
                env=child_env(**{database["env"]: os.environ[database["key"]]}))


# ---------------------------------------------------------------- servers ---

def railway_env(**extra: str) -> dict[str, str]:
    return child_env(RAILWAY_TOKEN=os.environ["RAILWAY_TOKEN"], RAILWAY_NO_AUTO_UPDATE="1", NO_COLOR="1", **extra)


def set_image(environment: str, component: str, image: str, registry_user: str) -> None:
    run(["railway", "config", "apply", "--yes", "--file", str(HERE / "railway" / "railway.ts")],
        cwd=HERE, env=railway_env(TARGET=environment, COMPONENT=component, IMAGE=image, REGISTRY_USER=registry_user,
                                  GHCR_READ_TOKEN=os.environ["GHCR_READ_TOKEN"]))


def deployments(service: str) -> list[dict]:
    """The service's deployments, newest first. Asks again for a while: a stumble of Railway's API says nothing
    about the deployment, and must not undo a good one."""
    start = time.monotonic()
    while True:
        try:
            found = json.loads(read(["railway", "deployment", "list", "--service", service, "--limit", "20", "--json"],
                                    env=railway_env()))
            return sorted(found, key=lambda d: d["createdAt"], reverse=True)
        except (DeployError, ValueError) as why:
            if time.monotonic() - start > SILENCE:
                raise DeployError(f"Railway does not answer about {service}: {why}") from None
            time.sleep(PAUSE)


def image_of(deployment: dict) -> str | None:
    return (deployment.get("meta") or {}).get("image")


def serving(found: list[dict]) -> str | None:
    """The image serving now, or None when it was built by Railway itself."""
    return next((image_of(d) for d in found if d["status"] == HEALTHY), None)


def wait_healthy(service: str, image: str, known: set[str]) -> None:
    """Follows the deployment of this image that was not there before (known)."""
    start = time.monotonic()
    shown = None
    while (waited := time.monotonic() - start) < PATIENCE:
        found = deployments(service)
        new = next((d for d in found if image_of(d) == image and d["id"] not in known), None)
        if new is None and waited >= SETTLE and serving(found) == image:
            say(f"  {service}: already running this build")
            return
        status = new["status"] if new else "NOT STARTED"
        if status != shown:
            say(f"  {service}: {status.lower()}")
            shown = status
        if status == HEALTHY:
            return
        if status in FAILED:
            raise DeployError(f"{service} did not become healthy ({status.lower()})")
        time.sleep(PAUSE)
    raise DeployError(f"{service} was not healthy after {PATIENCE // 60} minutes")


def switch(environment: str, component: str, before: dict[str, list[dict]], image: str) -> None:
    """Moves the component's servers to this build and waits until every one serves it."""
    # Railway never shows a stored password, so its tool can't see that ours is new. Once a server runs our builds,
    # KEEP makes it set the password every time: a new GHCR_READ_TOKEN takes effect with the next deployment.
    first = any(serving(found) is None for found in before.values())
    set_image(environment, component, image, OWNER if first else KEEP)
    for service, found in before.items():
        wait_healthy(service, image, {d["id"] for d in found})


def deploy_servers(recipe: dict, environment: str, server: str) -> None:
    component, services = recipe["component"], recipe["services"]
    say(f"\nServers: {', '.join(services)}")
    before = {s: deployments(s) for s in services}
    running = {serving(found) for found in before.values()}
    previous = running.pop() if len(running) == 1 else None
    try:
        switch(environment, component, before, server)
    except DeployError as why:
        if previous in (None, server):
            raise DeployError(f"{why}. There is no one earlier build of ours to put back; Railway keeps an "
                              "unhealthy server's old version running") from None
        say(f"\n{why}. Putting the previous version back.")
        try:
            switch(environment, component, {s: deployments(s) for s in services}, previous)
        except DeployError as again:
            raise DeployError(f"{why}, and the previous version could not be put back: {again}. "
                              "Look at these servers in Railway now") from None
        raise DeployError(f"{why}. The previous version is back") from None


# ------------------------------------------------------------------ sites ---

def deploy_sites(recipe: dict, environment: str, files: Path) -> None:
    for site in recipe.get("sites", []):
        say(f"\nSite: {site['name']}")
        if site.get("prepare"):
            run(["bash", "-euo", "pipefail", "-c", site["prepare"]], cwd=files, env=child_env(TARGET=environment))
        run(["wrangler", "deploy", "--env", site["worker"][environment]], cwd=files,
            env=child_env(CLOUDFLARE_API_TOKEN=os.environ["CLOUDFLARE_API_TOKEN"],
                          CLOUDFLARE_ACCOUNT_ID="428ea87520c8e9e165626ee87159965c",
                          WRANGLER_SEND_METRICS="false"))


# ------------------------------------------------------------------- main ---

def deploy(environment: str, component: str, commit: str, files: str, server: str | None) -> None:
    if not re.fullmatch(r"[a-z][a-z0-9-]{1,40}", component):
        raise DeployError(f"not a component: {component}")
    if not re.fullmatch(r"[0-9a-f]{40}", commit):
        raise DeployError(f"not a commit: {commit}")
    check_reference(files, component, "-files")
    if server:
        check_reference(server, component)
    say(f"{component} {commit[:7]} to {environment}")
    for image in filter(None, (files, server)):
        check_signature(image, component, commit)

    with tempfile.TemporaryDirectory() as folder:
        unpacked = Path(folder)
        fetch(files, unpacked)
        recipe = load_recipe(unpacked, component)
        if bool(recipe.get("services")) != bool(server):
            raise DeployError("the recipe and the build disagree on whether this component has a server")
        check_keys(needed_keys(recipe, server), environment)
        say("Both builds are ours, made from this commit on main. Nothing is missing.")

        migrate(recipe, unpacked)
        if server:
            deploy_servers(recipe, environment, server)
        deploy_sites(recipe, environment, unpacked)
    say(f"\n{component} {commit[:7]} is on {environment}.")


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Deploy one component to one environment.")
    ap.add_argument("--environment", required=True, choices=ENVIRONMENTS)
    ap.add_argument("--component", required=True)
    ap.add_argument("--commit", required=True)
    ap.add_argument("--files", required=True)
    ap.add_argument("--server", default="")
    a = ap.parse_args(argv)
    try:
        deploy(a.environment, a.component, a.commit, a.files, a.server or None)
    except DeployError as why:
        print(f"::error title=Not deployed::{why}", flush=True)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
