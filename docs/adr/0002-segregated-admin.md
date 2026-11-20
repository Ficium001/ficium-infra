# 0002 — Admin stays segregated; changes only through `/admin/v1`

- Status: Accepted
- Date: 2026-11-20
- Decided by: KJ

## Context

`ficium-admin` runs two sites (app admin, portal admin) on their own Neon
database. Admin changes reach the App DB through an outbox, and one legacy
path still connects to the App DB directly (`api/_lib/sync-db.ts`). A
second copy of domain data in the admin database needs syncing and can drift.

## Decision

Keep admin segregated: separate sites, separate login audience, mandatory MFA,
its own database. The admin database holds only staff accounts, maker-checker
workflow state and the audit trail. An approved change takes effect by calling
the owning service's `/admin/v1` endpoint, applied idempotently (a command id,
so a retry cannot apply twice). Domain data lives only in the domain that owns
it: offers in the App DB, commission rules and bank setup in the cells or the
hub.

## Consequences

- Admin compromise cannot read a domain database directly.
- No sync job between the admin database and domain databases.
- Every admin function needs a domain endpoint; none may write SQL elsewhere.
- The legacy direct App DB path is removed once the HTTPS path is live.
