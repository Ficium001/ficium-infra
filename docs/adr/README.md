# Architecture decision records

One file per decision: context, decision, consequences. A decision is changed
by a new record that supersedes the old one, never by editing it.

| # | Decision | Status | Date |
|---|---|---|---|
| [0001](0001-cell-per-bank.md) | Every bank gets its own cell: API, database, key | Accepted | 2026-11-20 |
| [0002](0002-segregated-admin.md) | Admin stays segregated; changes only through `/admin/v1` | Accepted | 2026-11-20 |
| [0003](0003-identity-per-cell-audience.md) | Shared identity, one token audience per cell | Accepted | 2026-11-20 |
| [0004](0004-marketplace-hub.md) | A marketplace hub is the only shared bank-facing data | Accepted | 2026-11-20 |
| [0005](0005-fleet-migrations.md) | Fleet migrations: check every cell, then one at a time | Accepted | 2026-11-20 |
| [0006](0006-separate-repos.md) | Repositories stay separate, with shared CI and a published contract | Accepted | 2026-11-20 |
| [0007](0007-cloudflare-environments-ha.md) | Cloudflare edge; UAT and production from day one; HA where it is cheap | Proposed | 2026-11-30 |
| [0008](0008-keycloak-identity.md) | Keycloak replaces ficium-auth (realm per audience, Organization per bank; realms part superseded by 0009) | Accepted | 2026-12-05 |
| [0009](0009-realm-per-bank.md) | One Keycloak realm per bank; banks set their own sign-in security | Accepted | 2026-12-14 |
| [0011](0011-delivery-pipeline.md) | One delivery pipeline: every merge to UAT, the same build to production (replaces the release tag of 0007) | Proposed | 2026-12-24 |
| [0012](0012-requests-to-each-bank-copy.md) | Requests go straight to each bank's own copy; the borrower API is the hub (no separate service as in 0004) | Proposed | 2026-12-26 |

Context for all of them: [Target architecture](../architecture/TARGET_ARCHITECTURE.md).
