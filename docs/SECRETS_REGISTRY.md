# Secrets registry

Names only. **No value ever goes in git, chat, tickets or the Vercel/Railway UI.** Doppler is the single source;
platforms receive values only through Doppler syncs. Generated from a scan of every repo's code (Nov 2026).

## Rules

1. **Doppler is the source of truth.** Layout `<project>/<config>`, configs `dev` (local), `uat`, `prd`. Edit in
   Doppler, let the sync push. A value edited in Railway/Cloudflare/GitHub is overwritten and is a finding.
2. **`VITE_*` is public.** Vite inlines any `VITE_*` variable the browser code references into the JS bundle.
   Only URLs and the Supabase *publishable* key may carry the prefix. CI on `ficium` blocks secret-looking
   `VITE_` names (PR #111); copy that guard to `ficium-portal` and `ficium-admin`.
3. **One key per service.** Never share an API key across services: a leak or revocation then hits one service.
   Where two services must hold the *same* value (HMAC pairs), store it once and use a Doppler secret reference.
4. **Rotate every 90 days** (FSC), immediately on suspicion, and when anyone with access leaves.
5. **Generate** with `openssl rand -hex 32` unless a provider issues the key.

## UAT and production segregation (ADR 0007)

Every layer is separate, so a leaked or mistaken UAT value can never open production:

| Layer | UAT | Production |
|---|---|---|
| Doppler config | `<project>/uat` | `<project>/prd` |
| Values | Today's keys (today's databases are UAT) | **Generated new. Never copied from UAT, never copied to UAT** |
| Railway | project `ficium-uat` (was `cheerful-fascination`), Singapore | project `ficium-prd`, Singapore |
| Supabase | today's App DB + Portal DB | new projects in a **separate Supabase organisation** (own members, billing, audit) |
| Neon (admin DBs) | `*-uat` | `*-prd` |
| Vendor keys | one UAT key per vendor | one production key per vendor: AWS IAM user, Anthropic workspace, Resend API key, Twilio subaccount |
| Signing keys | UAT JWT, MFA, HMAC, cron keys | own production set |
| Who can deploy | merge to `main` | an approved release ([ADR 0011](adr/0011-delivery-pipeline.md)) |
| Data | synthetic only | real |

Each Doppler sync connects **one config to one target** (e.g. `ficium-auth/uat` → Railway `ficium-uat` / `ficium-auth`).
There is no sync from a `uat` config to anything in `ficium-prd`, or the reverse. Review syncs whenever one is added.

Doppler's Developer plan cannot restrict *who* sees `prd`. Before a second person gets Doppler access, or before
real customer data, move to Doppler Team for per-environment access and longer audit logs.

## Doppler projects

| Doppler project | Configs | Sync targets |
|---|---|---|
| `ficium-app` | `uat`, `prd` | Railway `ficium-api` (borrower API) in each environment's project; `VITE_*` values feed the Cloudflare frontend deploy |
| `ficium-portal` | `uat`, `prd` | Cloudflare frontend deploy only (public config) |
| `ficium-admin` | `uat_app`, `uat_portal`, `prd_app`, `prd_portal` (branch configs) | Railway `admin-app-api` / `admin-portal-api` |
| `ficium-portal-api` | `uat`, `prd` (one config per bank cell later: `prd_mcb`, …) | Railway `ficium-portal-api` |
| ~~`ficium-auth`~~ | `uat`, `prd` | **Retired 11 Dec 2026** (ADR 0008 step 4): delete the project once the service is gone |
| `ficium-tunnel` | `uat`, `prd` | Railway `cloudflared`: `TUNNEL_TOKEN` only |
| `ficium-rating-engine` | `uat`, `prd` | Railway `ficium-rating-engine` (move from US West to Singapore) |
| `ficium-pipeline` | `uat`, `prd` | GitHub environments `uat`, later `production`, on `ficium-infra`: every key that can deploy ([PIPELINE.md](PIPELINE.md), Keys) |
| `ficium-deploy` | `uat` | Actions secrets on `ficium`, `ficium-portal`, `ficium-admin`: `PIPELINE_TOKEN`, which starts deployments, and `CLOUDFLARE_WORKERS_TOKEN` until that repository is on the pipeline |
| `cloudflare-terraform` | `prd` (account-wide admin keys) | GitHub environments `cloudflare-uat`, `cloudflare-prd` on `ficium-infra` |
| `ficium-backups` | `uat`, `prd` | GitHub environment `backups` on `ficium-infra` (nightly backup: write token, DB logins, storage keys) |
| `ficium-backups-restore` | `uat`, `prd` | GitHub environment `restore-test` on `ficium-infra` (read-only token, restore-test key) |
| `github-ci` | `uat`, `prd` | GitHub Actions / Dependabot secrets on `ficium-portal-api` and `ficium` |
| `ficiumdev` | `dev` | Local agent only (`doppler run`) |
| — | `ficium-infra` self-host compose: generated per customer deployment by `scripts/generate-secrets.sh`, never in Ficium's Doppler | — |
| — | **Supabase Vault** (DB-side copies, e.g. `admin_outbox_cron_secret`, marketplace sync URL/secret) | Manual: update in the same change as Doppler |

**Moving existing values into Doppler without exposing them:** Railway → service → Variables → **Raw Editor**
→ copy → Doppler config → **Import** (paste .env) → save. For Vercel: `vercel env pull` → import → delete the
local file. Only after the import is complete, add the Doppler → Railway sync, which then owns those variables.

### Cloudflare Access service tokens (machine callers)
One token per caller, each valid for one path only (`terraform/cloudflare/modules/environment/machine_access.tf`),
from `terraform output machine_tokens`. Kept in Doppler `ficium-tunnel/<env>` as the reference copy, plus:

| Token | Caller's store |
|---|---|
| `outbox_dispatch` | App DB Supabase Vault: `admin_outbox_cf_access_id`, `admin_outbox_cf_access_secret` |
| `keepalive` (UAT only) | GitHub Actions secrets on `ficium`: `CF_ACCESS_CLIENT_ID`, `CF_ACCESS_CLIENT_SECRET` |
| `app_db_jobs` (UAT only) | App DB Supabase Vault: `app_jobs_cf_access_id`, `app_jobs_cf_access_secret` |

### `ficium-tunnel`
`TUNNEL_TOKEN` (S). Lets a connector serve that environment's hostnames. One per environment, from
`terraform output tunnel_token` or Zero Trust → Networks → Tunnels.

### `ficium-admin` (Railway admin APIs)
`ADMIN_SITE` (C, `app` | `portal`) and `PORT` (C) per branch config, plus the secrets below.

Legend: **S** secret · **C** config (not secret, still lives in Doppler) · **P** public by design.

### `ficium-app`
| Name | Kind | Notes |
|---|---|---|
| `SUPABASE_SERVICE_ROLE_KEY` | S | Bypasses RLS on the App DB. Highest blast radius in this project. |
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` | S | KYC (Rekognition). IAM user scoped to Rekognition only. |
| `ADMIN_SECRET` | S | KYC admin face endpoints. |
| `KYC_SETUP_SECRET` | S | KYC setup endpoint. |
| `ANTHROPIC_API_KEY` | S | Fia, market summary, vision. Own key, not shared with rating engine. |
| `RESEND_API_KEY` | S | Own key. |
| `CRON_SECRET` | S | Also in Supabase Vault (market refresh cron). |
| `INTERNAL_API_SECRET`, `APP_SERVICE_SECRET` | S | `APP_SERVICE_SECRET` is shared with `ficium-portal-api`: reference. |
| `INTEGRATION_B2I_SIGNING_KEY` | S | HMAC; same value as portal-api `INTEGRATION_B2I_VERIFY_KEYS`. |
| `INTEGRATION_ACCEPT_SIGNING_KEY` | S | HMAC; same value as portal-api `INTEGRATION_ACCEPTANCE_VERIFY_KEYS`. |
| `INTEGRATION_I2B_VERIFY_KEYS` | S | Holds portal-api's `INTEGRATION_I2B_SIGNING_KEY`. List: rotation-ready. |
| `BANK_KEY_ROOT` | S | Only with `BANKS_OWN_API`. Root of the keys of banks with their own copy (ADR 0012): 32+ random characters. List: new one first, old one after it while the copies change over. A copy never holds it, only the values derived for it. |
| `BANKS_OWN_API`, `BANK_API_URL` | C | Which banks have their own copy, and where: `https://{bank}-api-uat.ficium.net`. Same values in `ficium-admin/<env>_portal` and `ficium-portal`. |
| `ADMIN_SYNC_VERIFY_KEYS` | S | Admin → app channel. List. |
| `SUPABASE_URL`, `PORTAL_API_URL`, `INTEGRATION_PEER_URL`, `INTEGRATION_ACCEPT_URL`, `INTEGRATION_DOCUMENTS_URL`, `INTEGRATION_ACCEPTANCE_ENABLED`, `INTEGRATION_DOCUMENTS_ENABLED` | C | |
| `VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY`, `VITE_PORTAL_API_URL`, `VITE_PORTAL_URL` | P | |
| ~~`VITE_AWS_ACCESS_KEY_ID`~~, ~~`VITE_AWS_SECRET_ACCESS_KEY`~~, ~~`VITE_ADMIN_SECRET`~~ | — | **Delete** after PR #111 is live. |
| ~~`FICIUM_SHARED_TOKEN`~~ | — | **Delete**: vestigial CI step, `@ficium/shared` is no longer a dependency. |

### `ficium-portal`
`VITE_AUTH_URL`, `VITE_PORTAL_API_URL`, `VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY` — all **P**. Nothing secret
may ever be added here (it's a browser-only app).

### `ficium-admin`
| Name | Kind | Notes |
|---|---|---|
| `ADMIN_DB_WORKER_URL` | S | Connection string with password. |
| `CRON_SECRET` | S | Also in Supabase Vault as `admin_outbox_cron_secret`. Own value, not the app's. |
| `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` | S | App config only. R2 API token scoped to bucket `ficium-media-<env>`, Object Read & Write. Replaces Vercel Blob (`BLOB_STORE_ID`, delete after cutover). |
| `R2_ACCOUNT_ID`, `R2_BUCKET`, `MEDIA_PUBLIC_URL` | C | App config only. `MEDIA_PUBLIC_URL` = `https://media<suffix>.ficium.net`. |
| `ADMIN_DB_API_URL`, `FICIUM_AUTH_URL`, `STAFF_EMAIL_DOMAIN` | C | |
| `VITE_ADMIN_SITE` | P | |

### `ficium-portal-api`
| Name | Kind | Notes |
|---|---|---|
| `DATABASE_URL` | S | Portal DB. |
| ~~`APP_DATABASE_URL`~~ | S | **Retired.** No code reads it and Railway has none (11 Dec 2026); the two sides talk only through the contract. Delete from Doppler `ficium-portal-api` (uat, prd). It used the App DB `postgres` login: rotate that password if it was not changed after 3 Dec. |
| `PORTAL_SUPABASE_SERVICE_KEY` | S | Bypasses RLS on the Portal DB. |
| ~~`APP_SUPABASE_ANON_KEY`~~ | P | **Retired** (no code reads it). Delete from Doppler `ficium-portal-api`. |
| `ESIGN_OTP_PEPPER` | S | Rotating only invalidates OTPs in flight. |
| `RESEND_API_KEY` | S | Own key. |
| `APP_SERVICE_SECRET` | S | Reference to `ficium-app`. |
| `INTEGRATION_I2B_SIGNING_KEY` | S | HMAC; same value as app `INTEGRATION_I2B_VERIFY_KEYS`. |
| `KEYCLOAK_PROVISIONER_SECRET` | S | Client secret of the Keycloak service account that creates and resets bank users (manage-users, view-events). Rotate in Keycloak, then here. |
| `INTEGRATION_B2I_VERIFY_KEYS`, `INTEGRATION_ACCEPTANCE_VERIFY_KEYS`, `ADMIN_COMMAND_VERIFY_KEYS` | S | Lists: rotation-ready. |
| The same four in the config of a bank's own copy (`<env>_<bank>`) | S | Derived, not random: `HMAC-SHA256(root, "b2i:<bank>")` and so on, uses `b2i`, `i2b`, `accept` with the root of `ficium-app`, `admin` with the root of `ficium-admin/<env>_portal` (ADR 0012). With `CELL_BANK=<bank>` and `INTEGRATION_PEER_URL=…/api/internal?op=events&bank=<bank>`. |
| `KEYCLOAK_ISSUER`, `KEYCLOAK_AUDIENCE`, `KEYCLOAK_STAFF_ISSUER`, `KEYCLOAK_INTERNAL_URL`, `ALLOWED_ORIGINS`, `ALLOWED_ORIGIN_REGEX`, `PLATFORM_INSTITUTION_ID`, `INTEGRATION_PEER_URL`, `INTEGRATION_PUBLIC_BASE_URL`, `CLIENT_APP_URL`, `ESIGN_EMAIL_FROM`, flags/intervals/pool sizes | C | |

### `ficium-auth` (retired 11 Dec 2026)

ficium-auth was replaced by Keycloak (ADR 0008). Its service, sync and every value below are to be
deleted; nothing reads them. Kept here until the Doppler project is removed.

| Name | Kind | Notes |
|---|---|---|
| `DB_URL` | S | |
| `JWT_PRIVATE_KEY` | S | RS256 signing key. **See code gap 1 before rotating.** |
| `JWT_PUBLIC_KEY` | P | Served on JWKS. |
| `MFA_ENCRYPTION_KEY` | S | Fernet key encrypting every TOTP secret at rest. **See code gap 2: rotating it today locks every user out of MFA.** |
| `SUPABASE_SERVICE_KEY` | S | |
| `REDIS_URL`, `REDIS_PASSWORD` | S | |
| `RESEND_API_KEY` | S | Own key. |
| `SUPABASE_JWT_SECRET` | S | **Must stay EMPTY in every config.** If set, tokens silently switch from RS256/JWKS to HS256. |
| `LDAP_BIND_PASSWORD` | S | Only when LDAP is enabled for a bank deployment. |
| Cookie, TTL, lockout, password-policy, Argon2, MFA policy, `ALLOWED_ORIGINS`, `PORTAL_PUBLIC_URL`, `ADMIN_PUBLIC_URL`, `STAFF_*` | C | |

### `ficium-rating-engine`
`ANTHROPIC_API_KEY` (S, own key), `OPENAI_API_KEY` (S), `RATING_ENGINE_API_KEY` (S, callers hold the same value: reference),
`RATING_ENGINE_CORS_ORIGINS`, `PORT` (C).

### Retired (Dec 2026)
`APP_DATABASE_URL` (ficium-portal-api), `APP_DB_SYNC_URL` and `APP_DB_CA_CERT` (ficium-admin): direct
connections to the App DB, replaced by the signed integration contract and the admin channel in Nov 2026.
No code reads them. Delete them from every Doppler config; the old passwords die with the postgres
password reset at the end of phase 1b. `SUPABASE_SERVICE_KEY` and `SUPABASE_URL` left `ficium-auth` on
3 Dec 2026 (it now connects as role `ficium_auth`, portal-api db/080).

### `github-ci`
Configs `uat` (today's databases) and `prd` (empty until production exists; own values).

| Name | Kind | Role | Used by |
|---|---|---|---|
| `PORTAL_DB_DSN` | S | `ci_readonly` on the Portal DB (`ficium-portal-api` db/079): reads every Ficium table, writes nothing | schema-baseline, reconcile, canary, `migrate --check`, check_privileges |
| `APP_DB_DSN` | S | `ci_readonly` on the App DB (`ficium` 20261203100000) | `ficium` schema-baseline; reconcile, canary |
| `PORTAL_DB_TEST_DSN`, `APP_DB_TEST_DSN` | S | Today `postgres`. Next: a `ci_tester` role with only what the suites need | integration-tests: the suites write rows (rolled back) and `SET ROLE` |

Sync `uat` to **both** repos' Actions secrets. Dependabot secrets on `ficium-portal-api` need the same two
`*_DB_DSN` values; set them by hand if the Doppler GitHub sync does not cover Dependabot.

Setting a password (never in git or chat): `openssl rand -hex 32`, then in the Supabase SQL editor of that
project `alter role ci_readonly password '<value>';`. Through the pooler the user name is
`ci_readonly.<project-ref>`; keep the host and port of the existing DSN (session pooler, 5432).
A different password per database.

### `ficium-pipeline`
| Name | Kind | Notes |
|---|---|---|
| `RAILWAY_TOKEN` | S | Project token of that environment's Railway project. Changes every server in it. |
| `GHCR_READ_TOKEN` | S | GitHub classic token, `read:packages` only (the registry takes no other kind). Railway stores a copy to download our builds; the pipeline renews it with every deployment. |
| `CLOUDFLARE_WORKERS_TOKEN` | S | Publishes Workers and nothing else. |
| `ADMIN_DB_OPERATOR_URL` | S | Neon `neondb_owner`, direct connection: migrates both admin databases. Highest blast radius in this project. |
| `APP_DB_OPERATOR_URL`, `PORTAL_DB_OPERATOR_URL` | S | Supabase `postgres`, session connection: migrate the App DB and the Portal DB. As powerful as the one above. |

`PIPELINE_TOKEN` (S, in `ficium-deploy`): GitHub fine-grained token, `ficium-infra` only, Actions read and write. Starts
any workflow there; cannot change one or read a key.

### `ficiumdev`
`ANTHROPIC_API_KEY`, `FICIUM_OPENAI_API_KEY`, `GITHUB_TOKEN` (S; fine-grained PAT: Ficium repos only, Contents/PRs/
Workflows read-write, Metadata read, 30-day expiry). Rest is config.

## Rotation runbook

Do one item at a time. Each: **create new → put in Doppler → sync/redeploy → verify → revoke old.**

### P0 — now
1. **GitHub PATs.** Revoke the old PAT and the classic PAT pasted into chat on 2026-11-05 (enterprise/org-admin
   scopes). Replace with the fine-grained token above in `ficiumdev/dev`.
2. **AWS (KYC).** New access key on a Rekognition-only IAM user → `ficium-app/prd` → merge PR #111 → run one KYC
   check end to end → deactivate the old key, wait 24h, delete. Delete the three `VITE_` variables.
3. **`ADMIN_SECRET`, `KYC_SETUP_SECRET`.** Generate, store, redeploy. Nothing else holds them.
4. **Supabase service keys (App DB and Portal DB).** Move each service to its own Supabase *secret API key*
   (one per service, revocable alone), then disable the legacy `service_role` key. Do **not** rotate the legacy
   JWT secret: it logs every user out.
5. **Database passwords** (`DATABASE_URL`, `DB_URL`, admin URLs, CI DSNs). Reset in Supabase,
   update every Doppler project that holds that DSN in the same window, redeploy. Brief errors until all are updated.

### P1 — within the 90-day cycle
6. **Integration HMAC keys** (zero downtime; verifiers accept lists): add the new key to the verifier's list →
   deploy verifier → switch the signer to the new key → deploy → remove the old key from the list.
7. **`CRON_SECRET` (app, admin), `INTERNAL_API_SECRET`, `APP_SERVICE_SECRET`.** Update Supabase Vault in the same
   change where a copy exists.
8. **Provider keys** (Anthropic, OpenAI, Resend): issue one per service, then revoke the shared one.
9. **`ESIGN_OTP_PEPPER`, `RATING_ENGINE_API_KEY`.**

### Blocked until code changes
- **Code gap 1, JWT signing key:** `ficium-auth` hard-codes `kid = "ficium-auth-rs256-v1"` and serves one key.
  Rotation needs the kid from config and JWKS serving old + new during the overlap.
- **Code gap 2, MFA key:** a single `Fernet` key. Needs `MultiFernet` (new key first, old keys still decrypt)
  plus a re-encrypt job, then the old key can go.
