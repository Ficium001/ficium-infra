# 0005 — Fleet migrations: check every cell, then one at a time

- Status: Accepted (runner and schema baseline implemented 2026-11-20)
- Date: 2026-11-20
- Decided by: KJ

## Context

Three merged migrations once never reached production (Aug 2026), which led
to the `ops.schema_migration` ledger and `scripts/migrate.py` (Oct 2026).
With a database per bank (0001), one schema change has to reach many
databases, and a failure must not leave the fleet half-migrated in an unknown
state.

## Decision

`ficium-portal-api/scripts/migrate.py --cells cells.json`:

- Cells are listed in rollout order (internal test cell first). The file names
  the environment variable for each DSN; connection strings are rejected.
- `--apply` checks every cell before changing any: an unreachable cell, an
  edited file or an orphaned ledger row stops everything.
- One cell at a time, under an advisory lock; the first failure stops the
  rollout. Each file and its ledger row are one transaction.
- A database with no ledger is migrated only with `--cell NAME --fresh`, and
  only if it holds no Ficium schema. `--baseline` runs on one cell.
- Migrations are expand/contract, so a release works on the current and the
  previous schema; the release waits until every cell reports the new version.
- `--status --json` feeds the fleet page; `--check` runs in CI and daily.

## Consequences

- No silent partial rollouts; the stopping point is printed per cell.
- Destructive changes take two releases (add, then remove).
- New cells are built from `db/baseline/`, a schema-only snapshot of live
  (no rows), verified daily: a cell built from it plus the later files must
  dump identically to live. A change made on live without a `db/` file fails
  that check, so hand hotfixes can no longer drift silently.
