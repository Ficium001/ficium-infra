# 0012 — Requests go straight to each bank's own copy; the borrower API is the hub

- Status: Proposed
- Date: 2026-12-26
- Decided by: KJ (accepted by merging the pull requests named `feat/banks-own-copies`)
- Changes: [0004](0004-marketplace-hub.md) (what is shared stays the same; there is no separate hub service)

## Context

A bank can have its own API and database (0001). Until now every request, offer and message passed through one
bank API. With several, something has to give each bank what is its own. 0004 planned a separate service for that,
with a database of its own.

The borrower API already does most of it: it holds the anonymised events in an outbox, in order, with retries. A
second service would add a deployment, a database, two more keys and a place where requests can get stuck, and it
would hold nothing the borrower side does not hold already.

## Decision

**1. The borrower API delivers to each bank.** One outbox, one line of delivery per event and bank. A bank whose
API is down waits alone; the others notice nothing, and it gets what it missed, in order, when it is back.

| Event | Goes to |
|---|---|
| A request, and its status | Every bank |
| A message, an identity a client agreed to share, what the client did after accepting | The one bank it concerns |
| The acceptance call, a document | The API that holds the offer |

**2. Where a bank is, is a setting.** Never a row in a database or a field in an event, so nothing that can be
changed at run time can send a client's identity to another address. The same two settings serve the borrower API,
the portal admin API and the bank portal:

    BANKS_OWN_API=absa,mcb
    BANK_API_URL=https://{bank}-api.ficium.net

A bank that is added receives every open request at once.

**3. Each copy has its own keys, derived from a root:** `HMAC-SHA256(root, "<use>:<bank>")` in hex, as the bank
realms' client secrets are (0009). Uses: `b2i`, `i2b`, `accept` (root of the borrower API), `admin` (root of the
portal admin API). A copy holds only its own four values, never a root. A root is replaced without a gap by putting
the new one in front of the old one.

**4. A bank speaks for itself only.** An event is checked with the key of the bank it says it comes from. Then the
database checks that the offer or institution in it belongs to that bank. The first event of a new institution
settles whose it is; `integration.move_institution()` changes it when a bank moves.

**5. What no single copy can know is worked out on the borrower side:** that bidding closed (added up over the
banks, said once), market figures (from the offers of every bank), and that another offer was accepted for good
(the others' offers then close in their own database).

**6. The admin site sees one portal.** A page about one bank asks that bank's copy. A list asks all and says so if
one cannot be reached, never showing fewer banks. A rule for every bank goes to every copy, the shared one last.

**7. The bank portal** calls the copy that goes with the address it was opened on. That is only the way there: a
copy refuses anybody who did not sign in with its bank (0009).

## Consequences

- No new service, database or cost until a bank gets its own copy.
- The shared bank API stays: banks without their own copy use it, applications from new banks arrive there, and it is
  the reference for the rules that are the same for all.
- In its own copy a bank does not see how many offers others made, nor other banks' rates. The portal leaves the
  column out and says why.
- A new copy starts with the standard rules. Ones that Ficium changed since must be copied when it is set up.
- Still by hand, until it is automated (needs the choice of host): creating the copy, its database, address and
  settings, and moving a bank that is on the shared API now.
- A bank's copy must run a version that knows event `request.status_changed` with the reason `settled`
  (ficium-portal-api db/137) before it is added.
