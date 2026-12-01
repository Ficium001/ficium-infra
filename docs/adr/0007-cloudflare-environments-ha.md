# 0007 — Cloudflare edge, UAT and production from day one, HA where it is cheap

- Status: Proposed
- Date: 2026-11-30
- Decided by: KJ (pending sign-off)

## Context

Frontends run on Vercel (Hobby, not allowed for commercial use), APIs on
Railway with public addresses, and there is no UAT. MCB's third-party risk
review will ask for: a WAF in front of every API, no direct origin access,
segregated test and production environments, a tested release path from one
to the other, and stated recovery targets. Cloudflare was chosen over Vercel
Pro on 2026-11-20 for the WAF, Tunnel and Access.

Constraints found on 2026-11-30:

- Railway's regions are US West, US East, EU West (Amsterdam) and Southeast
  Asia (Singapore). There is no Mumbai region.
- Supabase automatic failover (Multigres) is in alpha. Without it, a Supabase
  project is a single Postgres instance in one availability zone.
- Cloudflare's free Universal SSL certificate covers only one level of
  subdomain (`*.ficium.net`), not `*.portal.ficium.net`.
- Zone-level WAF, rate-limit and cache rulesets are one per phase per zone, so
  UAT and production cannot each own their own copy on `ficium.net`.

## Decision

### 1. Two environments now, DR later

| | UAT | Production |
|---|---|---|
| Who can reach it | Frontends and admin sites: invited people only, through Cloudflare Access. APIs: through the WAF, and only with a valid sign-in token | Public, through the WAF. Admin sites behind Access |
| Data | Synthetic only. Never a copy of production | Real |
| Railway | Project `ficium-uat` | Project `ficium-prd` |
| Databases | Current Supabase projects (App DB, Portal DB); Neon `*-uat` | New Supabase projects built from the baselines; Neon `*-prd` |
| Secrets | Doppler `uat` configs | Doppler `prd` configs. No value shared with UAT |
| Release | Merge to `main` | Tag `v*` on the same commit |

DR is a third environment, added later in a second region from the same code.

UAT APIs are not behind Access: a browser calling an API on another
subdomain, the mobile app, and service-to-service calls cannot carry an
Access login cleanly. They hold synthetic data only and still require a
signed-in token.

### 2. One region: Singapore

Production runs every database and every service in Singapore
(`ap-southeast-1` on Supabase, Southeast Asia on Railway, Singapore on Neon).
An API and its database must sit in the same region: a request makes several
database round trips, and each one across regions adds tens of milliseconds.
This supersedes the 2026-11-24 suggestion of Mumbai, which was made before
checking Railway's region list. UAT's App DB stays in Mumbai until it is
rebuilt, since UAT holds no real data.

Data protection and connectivity also favour Singapore:

- The Data Protection Act 2017 (s36) allows transfer abroad with proof of
  appropriate safeguards filed with the Commissioner. Neither region is
  barred; the vendor DPAs and the biometric DPIA are the safeguards.
- The Bank of Mauritius Guideline on Use of Cloud Services (2022, §9.1)
  makes a bank check that the host country's data protection law is
  equivalent to Mauritius's and does not block BoM audit or access.
  Singapore's PDPA (in force since 2014) under a recognised financial
  regulator is the easier answer for MCB's risk review than India's newer
  DPDP regime.
- Mauritius reaches Asia over SAFE (Cochin, Penang); its replacement T4 is
  planned to India and Singapore. Users terminate at Cloudflare Port Louis,
  so the ocean leg is paid once per request, not once per query.
- If a bank's regulator requires local hosting, only that bank's cell
  moves (Mauritius or on-prem). Hosting everything in Mauritius was
  rejected: none of Supabase, Railway or Neon offers it.

### 3. Hostnames: one level, hyphenated

| Service | Production | UAT |
|---|---|---|
| Borrower app | `app.ficium.net` | `app-uat.ficium.net` |
| Borrower API | `app.ficium.net/api/*` (same origin) | `app-uat.ficium.net/api/*` |
| Identity (ficium-auth) | `auth.ficium.net` | `auth-uat.ficium.net` |
| Bank portal | `portal.ficium.net` | `portal-uat.ficium.net` |
| Institution (portal) API, shared by every bank today | `portal-api.ficium.net` | `portal-api-uat.ficium.net` |
| Bank cell API, once a bank has its own cell | `<bank>-api.ficium.net` | `<bank>-api-uat.ficium.net` |
| App admin | `admin-app.ficium.net` | `admin-app-uat.ficium.net` |
| Portal admin | `admin-portal.ficium.net` | `admin-portal-uat.ficium.net` |

A page and its API share an origin wherever the page calls its own API: the
borrower app's `/api/*` goes to the borrower API, and each admin site's
`/api/*` and `/auth/*` go to that site's admin API and to ficium-auth. The
static Worker is attached by route, Worker-less routes let those paths fall
through to the Tunnel, and `cloudflared` routes by hostname and path. No CORS
is opened and every CSP stays `connect-src 'self'` for these calls. The bank
portal calls ficium-auth and its cell cross-origin, so it uses a custom
domain.

`<bank>.portal.ficium.net` from the target architecture would need Advanced
Certificate Manager. Routing by `<bank>-api` gives the same isolation with the
free certificate. If banks later want their own domain, that is Cloudflare for
SaaS, decided then.

### 4. Origins have no public address

Every Railway service has public networking off. A `cloudflared` service in
each Railway project (two replicas in production) connects out to Cloudflare
and forwards each hostname to a service on Railway's private network. The
only way in is through Cloudflare. Authenticated Origin Pulls (mTLS) was
rejected: Railway terminates TLS itself, so the services never see the client
certificate.

### 5. High availability: where it is cheap and real

| Layer | Production | UAT |
|---|---|---|
| Edge, DNS, WAF | Cloudflare anycast: HA by design | Same |
| Frontends | Static files on Workers: served from every Cloudflare location | Same |
| Tunnel | 2 `cloudflared` replicas | 1 |
| APIs (Railway) | At least 2 replicas per service, health checks, zero-downtime deploys | 1 replica, may sleep |
| Databases | Single instance per project, daily backups; point-in-time recovery switched on before the first real customer | Daily backups |
| Redis | Only if a service still needs it; replicas cannot share in-memory state | — |

Two replicas only help if every service is stateless. Anything held in
process memory (rate-limit counters, caches, sessions) must move to Postgres
or Redis first, or each replica enforces its own limit.

Database HA (automatic failover) is not adopted yet: Supabase's is alpha, and
a bank-facing production database should not run on alpha software.
Revisit when it is generally available, or move a database to a provider with
GA failover if MCB's review requires it. Until then the database is the one
single point of failure, and the recovery targets below say what that costs.

### 6. Security baseline on the zone

Full (strict) TLS, TLS 1.2 minimum, TLS 1.3 on, HSTS with subdomains,
DNSSEC, Cloudflare managed WAF and OWASP rules, rate limits on sign-in and
OTP routes, and caching switched off for every API hostname so one user's
response can never be served to another. Admin sites sit behind Access in
both environments, in front of ficium-auth's own MFA. KYC images and
documents go straight from the browser to storage with presigned URLs and
never pass through the proxy.

### 7. Everything is code

Cloudflare configuration lives in `terraform/cloudflare/` in this repo:

- `zone/`: settings and rulesets shared by both environments (one ruleset
  per phase per zone).
- `envs/uat/`, `envs/prd/`: each environment's DNS records, tunnel and Access
  applications.

State is kept in a private R2 bucket. No change is made in the dashboard
except the bootstrap steps in `terraform/cloudflare/README.md`. Secrets stay
in Doppler, never in Cloudflare or Terraform variables files.

### 8. One portal for every bank

The bank portal is one site and one build for all institutions. The bank is decided at sign-in, never by the
portal's address: today every bank is served by the shared `portal-api`. When a bank moves to its own cell, the
ficium-auth token carries that bank's cell API address; the portal accepts only `https://<bank>-api[-uat].ficium.net`
and calls it, and **each cell API rejects any token issued for another institution**. That check in the API, not
the routing in the browser, is the isolation guarantee.

## Recovery targets (to be confirmed by KJ)

Proposed for production until DR exists: lose at most 24 hours of data
(daily backup), back within 8 hours. With point-in-time recovery on: at
most 5 minutes of data. These are the numbers to give MCB, and the reason
point-in-time recovery comes before the first real customer.

## Consequences

- Same build in UAT and production: what was tested is what ships.
- The APIs cannot be reached except through the WAF.
- About $25 a month for Cloudflare Pro; Workers, Tunnel and Access are free at
  this size. Production replicas roughly double Railway compute.
- Vercel is shut down after cutover. The 12 Vercel functions must move into
  a FastAPI borrower API first: that is the critical path.
- Until database failover is adopted, a Supabase zone outage takes
  production down. That is accepted for launch and written down here.
