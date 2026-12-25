# Ficium end-to-end tests

Playwright tests of the **deployed** platform: borrower app, institution portal,
portal-api, auth, rating engine, admin site. Unit and integration tests stay in
each app's repo; this suite checks the running system from the outside.

## What runs now (UAT, read-only, every 6 hours)

Targets are the ADR 0007 hostnames (`*-uat.ficium.net`), overridable per environment
(`tests/targets.ts`). The front ends sit behind Cloudflare Access: with a service token
(`CF_ACCESS_CLIENT_ID` / `CF_ACCESS_CLIENT_SECRET`, repo secrets) every check runs; without
one, the checks that need the page itself skip and say so, and the rest still run.

| Suite | Checks |
|---|---|
| `api/health` | portal-api and ficium-auth answer; each front end answers (page, or the Access gate, never 5xx); both Keycloak realms publish discovery with their own issuer, PKCE S256 and RS256 keys (no private part, at least 2048-bit); the Keycloak admin console is not open |
| `api/access-control` | protected routes refuse anonymous and forged-token callers cleanly (no 5xx, no stack traces); admin APIs on both admin sites refuse; unsigned admin and contract calls refused |
| `api/transport` | HSTS of at least 6 months on every host; nosniff and clickjacking protection; CORS does not trust arbitrary origins (portal-api, Keycloak) |
| `web/apps` | borrower app loads cleanly; portal and both admin sites hand sign-in to the right Keycloak realm with PKCE S256 and get a sign-in page; a wrong bank password is refused without saying whether the account exists |

**One journey runs too** (`journeys/bank-api`), after every deployment, on PRs and by hand: a test request gets a
bid through the bank API, its client accepts, and the deal opens. No client is told and no fee is charged. Each run
leaves one test deal. It needs the repository secret `E2E_BANK_API_KEY`: in the bank portal of a **test bank**, a key
with the scopes `marketplace:read`, `bids:read`, `bids:write`, `pipeline:read`, `clients:read` and `tests:write`,
approved by a second administrator. That bank needs the personal loan product, the Deals module, and no second person
on bids. Without the key the journey is skipped and the report says so.

The rating engine has no public address; its checks run only where `E2E_RATING_URL` is set.
Nothing here creates business data. The failed-login probe writes a Keycloak event, so it runs
on PRs and manual runs only, never on the schedule.

## Full user journeys: UAT only

Journeys create real records (requests, bids, deals, bookings, commission
events), send notifications and hit banks' queues, so they must not run against
production. They need:

1. the UAT environment (separate databases and deployments),
2. seeded test tenants: a borrower with verified KYC, two test banks with the
   deals module and a deal template, an admin maker and checker,
3. their credentials and TOTP seeds as GitHub secrets, never in this repo.

Planned journeys: sign-up and KYC → post a request → bank bids (and a second
bank declines) → borrower accepts → deal stages with maker-checker → documents
and e-sign → booking → commission at the scheduled rate; bank declines the deal →
borrower sees "declined"; admin sets a commission rate (four-eyes).
They will live in `tests/journeys/` and run only when `E2E_ENV=uat`.

## Run locally

```bash
cd e2e && npm ci && npx playwright install chromium
npm test                 # everything
npm run test:api         # no browser
E2E_PORTAL_URL=https://uat-portal.example npm test   # any target can be overridden
```
