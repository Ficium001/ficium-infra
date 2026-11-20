# 0004 — A marketplace hub is the only shared bank-facing data

- Status: Accepted
- Date: 2026-11-20
- Decided by: KJ

## Context

Every bank must see every anonymised borrower request to bid on it, but
nothing else from any other bank. With a cell per bank (0001), something has
to hold the shared requests and deliver each bank's own events to it. The
borrower and institution sides already talk only through the
`ficium-integration` contract.

## Decision

A marketplace hub holds the anonymised Phase 1 requests and the routing state.
It receives request events from the Borrower API and delivers to each cell
only that cell's events (its bids, acceptances, deal progress), signed with a
per-bank key in each direction. Cells never read the hub's database or each
other's. The hub keeps the contract rules: no direct identifiers in Phase 1,
direction enforced, additive changes stay in the same version.

## Consequences

- The hub is the one shared component on the bank side; keep it small and
  data-poor (no names, no PII, no bank data beyond routing).
- A per-bank signing key means a leaked key affects one bank.
- The hub is split out of `ficium-portal-api`, where this logic lives today.
- Cross-bank reporting comes from hub and cell events, never cross-database
  queries.
