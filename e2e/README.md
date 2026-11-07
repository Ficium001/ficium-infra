# Ficium end-to-end tests

Playwright tests of the **deployed** platform: borrower app, institution portal,
portal-api, auth, rating engine, admin site. Unit and integration tests stay in
each app's repo; this suite checks the running system from the outside.

## What runs now (production, read-only, hourly)

| Suite | Checks |
|---|---|
| `api/health` | every service answers; JWKS publishes RS256 keys (no private part, ≥2048-bit) |
| `api/access-control` | every protected route refuses anonymous and forged-token callers cleanly (no 5xx, no stack traces); unsigned admin and contract calls refused; wrong-password login doesn't reveal whether the account exists |
| `api/transport` | HSTS, nosniff, clickjacking protection; CORS doesn't trust arbitrary origins |
| `web/apps` | borrower app and portal load with no JavaScript errors or failed assets, desktop and mobile; portal login form works and rejects a bad password |

Nothing here creates business data. The two failed-login probes do write an
auth audit event, so they run on PRs and manual runs only, never on the schedule.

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
