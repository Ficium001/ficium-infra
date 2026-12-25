# Delivery pipeline

A merge to an app repository's `main` puts that commit on UAT, by itself, once its checks have passed.
Production will get the same build, never a new one ([ADR 0011](adr/0011-delivery-pipeline.md)).

Ready for all five app repositories. Each joins when its own pull request (`deploy/pipeline.json`,
`deliver.yml`) is merged: `ficium-admin` first, and the others once it has proven itself.

| Repository | What a merge brings to UAT | Before it joins |
|---|---|---|
| `ficium-admin` | both admin databases, both APIs, both sites | `ADMIN_DB_OPERATOR_URL` |
| `ficium-portal` | the bank portal | nothing |
| `ficium` | App DB, borrower API, borrower app | `APP_DB_OPERATOR_URL` |
| `ficium-portal-api` | Portal DB, bank API | `PORTAL_DB_OPERATOR_URL`; `PORT` = `8000` in Doppler `ficium-portal-api` / `uat` |
| `ficium-identity` | Keycloak | nothing. A Keycloak upgrade changes its own database at start, so there is no going back past one. |

From then on nobody applies a migration by hand: a runner stops when a database holds one that `main` does not have.

## What happens after a merge

| Step | Where | What |
|---|---|---|
| Checks passed | app repository, `build.yml` | Waits for the commit's own checks. One failure ends it here. |
| Build and sign | app repository, `build.yml` | Builds once: a server image, and a second image with everything else (pages, migrations, recipe). Signs both. |
| On UAT | this repository, `deploy.yml` | Starts the deployment below and waits for its result. |

`deploy.yml` runs `pipeline/deploy.py`, which stops at the first failure:

1. **Check.** Both images are signed by our `build.yml`, for this commit, on that repository's `main`. No key is missing.
2. **Databases.** The component's migrations, before any new code.
3. **Servers.** The new image on Railway. The old version serves until the new one answers its health check.
4. **Sites.** The pages, on Cloudflare.
5. **Check UAT** from the outside (`e2e/`).

Deployments of one component run one at a time. If several commits wait, only the newest is deployed.

## When it fails

| Failed at | What is live | What to do |
|---|---|---|
| Checks, build, signature, missing key | The previous version | Read the run; fix; merge or re-run. |
| Databases | The previous version. A migration is one transaction: the failed one left nothing, earlier ones stay. | Fix forward with a new migration. |
| Servers | The previous version: the script puts it back and says so. The sites are not touched. | Fix; merge. |
| Sites | New servers; the site that failed still has its old pages | Re-run the failed job. |
| Check UAT | The new version | Read the report. Go back if it is serious. |

## Going back

Actions → *Deploy to UAT* → the run of the version you want → **Re-run all jobs**. It deploys that run's build,
by digest, so nothing is rebuilt. GitHub allows this for 30 days; for an older one use **Run workflow** with the
commit and the two digests from its *Build and sign* log.

Databases do not go back. So a migration must always work with the version before it: add first, use it, remove
in a later release.

## Production

[`releases/production.json`](../releases/production.json) says what production runs: per component, a commit and its
builds. Only a pull request changes it.

1. Actions → *Prepare a production release* → Run workflow. It opens a pull request with the newest build of each
   component that passed UAT, and a link to what changed in each.
2. Merge it. `release.yml` checks again that UAT passed every build.
3. Approve the run. The components that changed are deployed one after the other (sign-in, bank API, borrower app,
   bank portal, admin) with `pipeline/deploy.py`, from the very builds UAT ran. The first failure stops the rest;
   *Re-run failed jobs* carries on.

To go back, revert the pull request and approve. Nothing can start a release except that file changing on `main`.

**Before the first release:** production's Railway project in `railway.ts`, its keys in the GitHub environment
`production` (below) with *Required reviewers* on, `deploy/production.env` in `ficium` and `ficium-portal`, the Worker
secrets of its sites, `main` protected, and Settings → Actions → General → *Allow GitHub Actions to create pull
requests*. Checking production from the outside after a release is not built yet.

## The recipe: `deploy/pipeline.json`

Each app repository says what it builds and deploys. The recipe travels inside the build, so production
follows the very recipe that worked on UAT.

| Field | Meaning |
|---|---|
| `component` | The repository's name |
| `checks` | Names of the checks that must pass on the commit |
| `build` | Commands that build it |
| `server`, `services` | The server's Dockerfile, and the Railway services that run it |
| `files` | What else the deployment needs from the repository (`deploy/` always comes along) |
| `databases` | `run`: the migration commands. They get the secret `key` of this repository's environment as `env`. |
| `sites` | `prepare`: run before publishing, with `TARGET` set. `worker`: the wrangler environment per target. |

How a server runs (copies, health check, region, shutdown) is code too, in
[`pipeline/railway/railway.ts`](../pipeline/railway/railway.ts). Railway applies it with every deployment and
touches no other service. Its variables stay with Doppler.

**Adding a repository:** its recipe, a `deliver.yml` like `ficium-admin`'s, its servers in `railway.ts`, its name in
`deploy.yml`'s list, and any new key below.

## Keys

Every key that can change UAT is in this repository's GitHub environment `uat`, readable only by workflows on
`main`. App repositories hold one token. It can start this repository's workflows, but not change them or read a key.

Set-up (KJ, once per environment):

1. **Environment.** This repository → Settings → Environments → New environment `uat`. Under *Deployment branches
   and tags* choose *Selected branches and tags* and add `main`.
2. **Doppler `ficium-pipeline` / `uat`** (new project), with:

   | Name | Where it comes from | What it can do |
   |---|---|---|
   | `RAILWAY_TOKEN` | Railway → project `cheerful-fascination` → Settings → Tokens, environment `production` (that project is UAT) | Change that project only |
   | `GHCR_READ_TOKEN` | GitHub → your Settings → Developer settings → Tokens (classic), scope `read:packages` alone | Download our builds. Railway needs it too; it accepts no other kind of token. |
   | `CLOUDFLARE_WORKERS_TOKEN` | The value already in `ficium-deploy` / `uat` | Publish Workers |
   | `ADMIN_DB_OPERATOR_URL` | Neon → `Ficium_admin` → Connect: role `neondb_owner`, connection pooling off | Migrate the admin databases |
   | `APP_DB_OPERATOR_URL` | Supabase → app project → Connect → *Session pooler* (port 5432, not 6543), user `postgres` | Migrate the App DB |
   | `PORTAL_DB_OPERATOR_URL` | Supabase → portal project → Connect → *Session pooler*, user `postgres` | Migrate the Portal DB |

3. **Sync** it: Integrations → GitHub → `ficium-infra`, target *Environment* `uat`.
4. **Doppler `ficium-deploy` / `uat`** (already synced to the app repositories): add `PIPELINE_TOKEN`. GitHub → your
   Settings → Developer settings → Fine-grained tokens: repository `ficium-infra` only, permission *Actions: Read
   and write*.

Give both GitHub tokens an expiry date and record it in the admin site, Setup → Keys and tokens. To rotate any of
these, change it in Doppler: the next deployment uses the new value, Railway included. A deployment that lacks a
key names it and stops before changing anything.

## Before making a repository private

- The app repositories first, this one last: GitHub lets only private repositories use a private one's workflows.
  Then here: Settings → Actions → General → Access → *Accessible from repositories owned by the user*.
- GitHub Pro first: on the Free plan a private repository has no environments, so no keys.

## Checking the pipeline itself

`python3 -m unittest discover -s pipeline/tests` runs `deploy.py` from start to finish against stand-ins, including
an unhealthy version, a failed migration, a build that is not ours and a missing key. CI runs it on every change to
`pipeline/`.
