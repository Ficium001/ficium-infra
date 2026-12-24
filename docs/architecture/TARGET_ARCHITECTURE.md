# Ficium — Target Architecture

_Agreed 20 November 2026. Decisions: [docs/adr/](../adr/README.md)._

This is where the platform is going, not a description of what runs today.
"Current state" and the gap list at the end say what exists now.

---

## 1. Principles

1. **Every bank is segregated.** Each bank gets its own cell: API deployment,
   database, encryption key and credentials. Nothing is shared between banks
   except anonymised marketplace requests.
2. **API-driven, everywhere.** Frontends are static files that call APIs. No
   browser talks to a database. No service reads another service's database.
3. **Portable by construction.** Every runtime dependency is an open standard
   with a self-hosted equivalent: containers, Postgres, S3-compatible storage,
   OIDC/JWT. The same images run on Railway or any cloud.
4. **Automated or not at all.** Creating a cell, migrating it, rotating its
   secrets and releasing to it are single automated actions. A manual
   per-bank step is a defect.
5. **Two locks on every door.** Each isolation boundary is enforced twice,
   independently (routing and token audience; per-cell credentials and RLS).

---

## 2. Shape

```mermaid
flowchart TB
  subgraph clients[Static frontends]
    BA[Borrower app<br/>web + mobile]
    BP[Bank portal]
    AA[App admin]
    PA[Portal admin]
  end
  EDGE[Edge: WAF, TLS, rate limits,<br/>routing by subdomain]
  BA & BP & AA & PA --> EDGE

  subgraph shared[Shared services]
    ID[Identity<br/>OIDC, MFA, per-cell audience]
    BAPI[Borrower API + worker]
    HUB[Marketplace hub<br/>anonymised requests only]
    ADM[Admin API<br/>workflow, audit]
    CP[Control plane<br/>cell registry, provisioning]
  end
  EDGE --> ID & BAPI & ADM
  EDGE -->|bank.portal.ficium.net| CELLS

  subgraph CELLS[Bank cells - one per bank]
    C1[Bank A: API + worker + DB + key]
    C2[Bank B: API + worker + DB + key]
  end

  BAPI <-->|signed events| HUB
  HUB <-->|signed events, per-bank key| CELLS
  ADM -->|/admin/v1| BAPI
  ADM -->|/admin/v1| CELLS
  CP -.provisions, migrates, releases.-> CELLS

  BAPI --- APPDB[(App DB + S3)]
  ID --- IDDB[(Identity DB)]
  ADM --- ADMDB[(Admin DB, Neon)]
  HUB --- HUBDB[(Marketplace DB)]
  CP --- CPDB[(Control-plane DB<br/>no customer data)]
```

### Components

| Component | Owns | Talks to | Today |
|---|---|---|---|
| Borrower app (web + Capacitor) | nothing (static) | Edge → Borrower API, Identity | `ficium` — still reads Supabase tables directly |
| Bank portal | nothing (static) | Edge → its bank's cell | `ficium-portal` — already API-only |
| App admin, Portal admin | nothing (static) | Edge → Admin API | `ficium-admin` (two sites) |
| Identity | identity DB | — | `ficium-auth` (banks); Supabase Auth (borrowers) |
| Borrower API + worker | App DB, borrower files (S3) | Hub (events) | `ficium/api` Vercel functions + Supabase |
| Marketplace hub | anonymised requests, routing state | Borrower API, cells (events) | inside `ficium-portal-api` |
| Bank cell (API + worker) | that bank's database and key | Hub (events) | `ficium-portal-api`, one shared database |
| Admin API | admin DB: staff, maker-checker state, audit | `/admin/v1` on Borrower API and cells | `ficium-admin/api` + Neon |
| Control plane | cell registry: bank → DSN env, key ref, version | Neon, Railway, Doppler, DNS APIs | not built |

---

## 3. Bank cells

A cell is one bank's complete institution side: the Institution API image
deployed for that bank alone, its worker, its Postgres database and its
encryption key. Same image for every bank; the cell knows only its own
`BANK_ID`, `DATABASE_URL`, signing key and token audience.

- **Routing.** `<bank>.portal.ficium.net` → that bank's cell. The portal is one
  static site; it calls the API on the subdomain it was loaded from.
- **Token audience.** Identity issues portal tokens with `aud=bank-<id>` and
  the bank's `institution_id`. A cell rejects any token whose audience or
  institution is not its own, so a misroute at the edge still fails closed.
- **Database connections.** One function opens a bank connection, and only
  from the verified token. A Semgrep rule fails CI on any other path. Each
  database stores its own bank id and the connection is refused on mismatch.
  RLS and `institution_id` columns stay inside each cell as the second lock.
- **Credentials.** A database role per cell with no DDL, no superuser and no
  `BYPASSRLS`. Migrations use a separate role that only the migration job
  holds. Credentials come from Doppler and are rotated automatically.
- **Encryption.** The most sensitive fields are encrypted with the bank's key
  (envelope encryption, key in a KMS). Deleting the key and database is
  offboarding and erasure, backups included.
- **Hosting.** Cell databases run on Neon (scale-to-zero, cheap when idle) or
  any Postgres 17+. Supabase-only features (`pg_cron`, `pg_net`, `vault`,
  Storage, `auth.users`) stay out of cells.
- **On-premise.** The bank keeps its clients' details and documents in its own
  database (Oracle, PostgreSQL, SQL Server, MySQL) and runs a small connector
  beside it, which calls the portal API. Its cell at Ficium holds references
  only ([0010](../adr/0010-on-premise-banks-keep-their-clients-data.md)).
- **Large banks** can additionally get dedicated workers, maintenance windows
  and scaling without affecting anyone else.

### Shared marketplace hub

The only data shared between banks is the anonymised Phase 1 request every
bank may bid on. The hub holds it, receives request events from the Borrower
API, and delivers to each cell only that cell's own events (its bids, its
acceptances, its deal progress), each direction signed with a per-bank key.
Cells never read each other's data and never read the hub's database.

### Cross-bank features

Commission, platform monitoring and reporting are built from events into a
reporting store. No query ever spans two cells.

---

## 4. Communication rules

1. Browser → API only. No database SDK in any frontend.
2. Borrower side ↔ institution side only through the
   [`ficium-integration`](https://github.com/Ficium001/ficium-integration)
   contract: signed events with an outbox and inbox, plus the one synchronous
   bid-acceptance call. Receivers accept the current and previous contract
   version, so cells on different releases interoperate.
3. Admin → domain only through each service's `/admin/v1` endpoints, applied
   idempotently. The admin database holds staff, workflow and audit, never a
   second copy of domain data.
4. Background work runs in a worker process from the same image as its API,
   with the queue in Postgres (`FOR UPDATE SKIP LOCKED`). No `pg_cron`,
   `pg_net` or platform crons in the target. Add Redis/Kafka only on measured
   need.
5. Service → service by HTTPS with mutual authentication (signed requests or
   mTLS), never by a shared database login.

---

## 5. Identity

- One identity service for banks and staff (`ficium-auth`), MFA mandatory for
  staff. Tokens are short-lived JWTs verified by published keys (JWKS), with a
  per-cell audience.
- Borrowers stay on Supabase Auth for now; its asymmetric JWTs verify the same
  way, so moving them later changes no API.
- Bank single sign-on (SAML, LDAP/AD) through a standard broker (Keycloak) in
  front of the identity service rather than hand-written SAML/LDAP code.

---

## 6. Operating the fleet

| Need | How |
|---|---|
| New bank | One control-plane action: create the Neon database and role, Railway service, Doppler config, subdomain and key; run `migrate.py --cell <bank> --apply --fresh`; health-check; register. Minutes, not a day. |
| Release | Staged: internal test cell first, then banks one at a time; automatic stop on a failed health check. |
| Schema change | Expand/contract migrations (add first, remove later) so a release works on the current and previous schema. `migrate.py --cells` checks every cell before changing any, migrates one cell at a time, stops at the first failure. The release waits until every cell reports the new version. |
| Drift | Daily `migrate.py --cells --check` plus a per-cell schema fingerprint compared with the expected one. |
| Visibility | Fleet page in portal admin: version, schema, health per bank. OpenTelemetry logs and traces from every cell to one place, tagged by bank. |
| Secrets | Doppler, one naming scheme per cell; automated rotation (create, update, verify, revoke old); alerts before expiry; no human sees a cell's database password. |
| Offboarding | Delete the cell's database and key; revoke its signing key at the hub. |
| Environments | UAT and DR are the same stack with different settings. |

---

## 7. Security controls by risk

| Risk | Primary control | Second lock |
|---|---|---|
| Request reaches the wrong bank | Subdomain routing + token audience check in the cell | Database knows its bank id; RLS and `institution_id` inside the cell; cross-bank tests in CI |
| A compromised API reaches many banks | One API deployment per bank, holding only that bank's credentials | Least-privilege role; per-bank KMS key for sensitive fields; alert on unusual access |
| A cell left on an old schema | Rollout blocked until every cell reports the new version | Daily drift check; fleet page |
| Secret sprawl | Doppler + automated rotation | Expiry alerts; GitHub App instead of personal tokens |
| Stolen staff login | Mandatory MFA, maker-checker | Admin sites closed to the public internet; append-only audit per cell |
| Application bugs | Pen test, Semgrep, permission tests on every PR | Isolation limits any one bug to one bank |

---

## 8. Not doing

- Microservices beyond the services above.
- Kubernetes.
- A copy of the portal inside a bank (0010).
- Kafka, or a move to AWS, before measured need.
- A shared database for banks.

---

## 9. Current state and gaps (20 Nov 2026)

| Area | Today | Gap to target |
|---|---|---|
| Institution side | One `ficium-portal-api`, one Portal DB shared by all banks, isolation by RLS | Cell-aware API (one bank per deployment, audience check), per-bank databases |
| Borrower side | Browser makes ~51 direct table queries and ~20 RPC calls via `supabase-js`; backend is 11 Vercel functions multiplexed with `?action=` to fit the Hobby 12-function limit | Borrower API (FastAPI, container, OpenAPI), built endpoint by endpoint |
| Migrations | Ledgers on every database (`ops.schema_migration`, `admin.migration_applied`, admin `meta.schema_migration`). Portal runner is fleet-aware, and new cells build from a verified schema snapshot of live (`db/baseline/`, Nov 20 2026; a cell built from it matched live line for line on plain Postgres 17) | `064_api_traffic.sql` merged Nov 17 but not applied on live. Still Supabase-shaped inside the snapshot: legacy `identity.*` keys to `auth.users` (stubbed), one `pg_cron` job needing a worker, dead `institution._call_provision_user` calling a missing `http` extension |
| Supabase coupling | `auth.uid()` in ~53 files, `pg_cron`, `pg_net`, `vault`, Storage | Auth shim exists for the Portal DB; jobs to workers; storage behind an S3 interface |
| Hard-coded hosts | Railway/Vercel URLs as config defaults in portal-api, auth, portal, borrower app | Required settings that fail closed |
| Self-hosted stack (this repo) | `docker-compose.yml` builds `ficium-portal/Dockerfile`, which does not exist; no Postgres service despite the on-prem model; rating engine absent; SAML/LDAP are config fields only (`ficium-auth/src/providers/` is empty) | None for on-premise banks: they run the connector (0010). Only a bank that wants the whole portal in its own cloud would need it |
| Rating engine | No callers; root container on Python 3.11 | Fold into the Institution API as a library |
| Contract package | Borrower app installs it from GitHub with a token in the Vercel install step; `ficium-portal-api` installs it from an archive URL that 404s since `ficium-integration` went private (CI and image build broken) | npm package on GitHub Packages; Python wheel vendored and hash-pinned |
| Admin | Segregated sites and Neon DB; one legacy direct App DB path (`sync-db.ts`) | HTTPS `/admin/v1` only |

## 10. Order of work

1. ✅ Fleet-aware migration runner (`ficium-portal-api/scripts/migrate.py`).
2. ✅ Schema baseline for new cells, plus CI that builds a cell from it and diffs it against live (daily and on every PR touching `db/`).
3. Cell-aware Institution API: one bank per deployment, audience check,
   single connection door, cross-bank tests.
4. Marketplace hub split out of the Institution API.
5. Control plane: provisioning, then staged releases and the fleet page.
6. Borrower API, endpoint by endpoint, until the borrower app has no database SDK.
7. Workers replace `pg_cron`/`pg_net`; storage behind S3; hard-coded hosts removed.
8. On-premise banks: client data in the bank's own database (0010, `ficium-portal-api/connector`). Replaces the self-hosted bundle.
