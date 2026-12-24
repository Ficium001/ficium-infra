# 0011 — One delivery pipeline: every merge to UAT, the same build to production

- Status: Proposed
- Date: 2026-12-24
- Decided by: KJ (proven on UAT first, then production); the design is accepted by merging this
- Supersedes: the "Release" row of [0007](0007-cloudflare-environments-ha.md) (tag `v*` on the same commit)

## Context

- Each repository deploys itself, in halves that do not know about each other. On the same push GitHub Actions
  publishes the site and Railway builds and starts the server; neither waits for the checks, and database changes
  are applied by hand. UAT can be half new, or run a commit whose tests failed.
- Railway and GitHub each build per environment. Production would run a build nobody tested.
- The keys that can deploy sit in several repositories.
- Railway stops reading `railway.json` on 1 January 2027, and no new service can use it. Production needs new services.
- A bank's review asks for a tested release path between segregated environments (0007).

## Decision

| | |
|---|---|
| Build | Once, in the app repository, after the commit's own checks, by one shared workflow (`build.yml`). Two images, named by digest and signed with the workflow's own identity, so there is no signing key to keep. |
| Deploy | One script, `pipeline/deploy.py`, for every component and both environments: check the signature, migrate, switch the servers, publish the sites. Then UAT is checked from the outside. |
| Keys | Only in this repository's GitHub environments, one per environment. An app repository holds one token, which can start this repository's workflows but not change them or read a key. |
| Servers | Their settings are code (`pipeline/railway/railway.ts`), applied with each deployment. Variables stay with Doppler. |
| UAT | Every merge to an app repository's `main`. |
| Production | A release: a pull request here that points `releases/production.json` at builds UAT has passed. Merging it deploys those digests with production's own keys; reverting it goes back. Built next, and rehearsed against UAT before it touches production. |

`ficium-admin` goes first: it has every kind of part (two databases, two servers, two sites) and only staff use it.
The others follow one at a time. Production comes when all of them run on UAT this way.

**Rejected.** *Railway's own deployments with "Wait for CI"*: builds again for each environment and knows nothing of
databases or sites. *Each repository deploying itself*: six copies of the logic and the keys. *A release tag per
repository*: does not say which versions belong together; a release pull request shows the whole set in one diff.

## Consequences

- What was tested is what ships: production gets the digest UAT ran.
- A merge reaches UAT a few minutes later than today, because it waits for the checks.
- A migration must work with the version before it, since databases do not go back.
- `main` of this repository decides what runs. Before production it needs branch protection (pull request and
  passing checks), and the `production` environment a required approval.
- Builds are stored in GitHub's registry. Railway needs its Pro plan to download private ones.
- If GitHub Actions is down nothing can be deployed. What is running is not affected.
