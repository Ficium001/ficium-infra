# 0001 — Every bank gets its own cell

- Status: Accepted
- Date: 2026-11-20
- Decided by: KJ

## Context

All banks share one Portal DB and one `ficium-portal-api`. Isolation between
banks depends on every RLS policy and every query being right. That has
already failed twice: `tenant_session()` once ran without `SET LOCAL ROLE
authenticated`, leaving every policy inert, and a cross-institution leak was
found in marketplace requests. Banks and the regulator also expect to see
their data held separately.

Options considered:

1. Shared database, RLS only (today).
2. Shared API, one database per bank.
3. One API deployment and one database per bank (a cell).

Option 2 still lets one compromised API reach every bank's credentials.

## Decision

Option 3. Each bank gets a cell: the Institution API image deployed for that
bank alone, its worker, its own Postgres 17+ database, its own encryption key
and its own credentials. Routing is by subdomain. The cell rejects tokens not
addressed to it. RLS and `institution_id` stay inside the cell as a second
lock. Cell databases avoid Supabase-only features so any Postgres can host
them, Neon by default and the bank's own for on-prem.

## Consequences

- A bug, misroute or compromise reaches one bank, not all of them.
- Offboarding and erasure are clean: delete the cell database and its key.
- On-prem is a cell in the bank's data centre, not a separate product.
- A fleet to run: provisioning, staged releases, drift checks and fleet
  visibility must be automated (control plane). Manual per-bank steps are
  defects.
- Always-on cost per cell; cells cannot scale to zero on Railway.
- Cells run different versions during a release, so the contract accepts the
  current and previous version.
- Cross-bank features (commission, monitoring) must come from events.
