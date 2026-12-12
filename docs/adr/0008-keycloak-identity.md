# 0008 — Keycloak replaces ficium-auth

- Status: Accepted
- Date: 2026-12-05 (decided 2026-12-02, sized 2026-12-03)
- Decided by: KJ
- Supersedes: the "identity service" part of 0003 (0003's per-cell audience still holds)

## Context

Bank users and Ficium staff sign in through `ficium-auth`, a FastAPI service written
in-house: passwords, sessions, TOTP, invites, resets, IP allow-lists. Every line of it
is Ficium's to secure and pen-test, and bank IT will ask for things it does not do:
single sign-on with the bank's own directory (SAML, LDAP/AD, Entra), passkeys, and a
product their risk team already knows. 0003 planned Keycloak only as an SSO broker in
front of `ficium-auth`; that keeps two identity systems.

## Decision

Keycloak replaces `ficium-auth` for bank users and staff. Borrowers stay on Supabase
Auth (0003).

| | |
|---|---|
| Realms | `ficium`: bank users, **one Organization per bank** (a realm per bank is fine at 5–20 banks and awkward at 200). `ficium-staff`: Ficium staff. `master`: Keycloak administrators only. |
| Apps | `ficium-portal` (realm `ficium`) and `ficium-admin` (realm `ficium-staff`): public clients, authorisation code + PKCE S256, no password or implicit grant. |
| Security baseline | MFA required for every user (TOTP or passkey), brute-force lockout, 5 min access tokens, 30 min idle / 10 h sessions, refresh-token rotation, email verification, no self-registration, login and admin events kept 90 days. |
| Tokens | APIs keep verifying JWTs against published keys (JWKS), so they do not care who issues them. Bank, role and per-cell audience (0003) become token claims mapped from the user's Organization and roles. |
| Database | Neon project `ficium-identity`, Singapore, Postgres 17, separate from every other database. Branches `prod` and `uat`. Database `keycloak` owned by a non-superuser `keycloak` role that cannot reach any other database. **Direct** endpoint, not the pooler. |
| Hosting | Railway, Singapore (same region as the database), one replica that never sleeps; HA later with jdbc-ping clustering. |
| Hostnames | Login on `auth.ficium.net` (`auth-uat.` for UAT) behind Cloudflare. Admin console on a separate hostname behind Cloudflare Access. |
| Configuration | Repo `ficium-identity`: pinned image, realm files, `verify.sh`, CI that boots the real image and checks it. No secrets in the repo; Doppler only. |

## Steps

1. **Foundation (done 2026-12-05).** Neon project and branches; repo with image,
   realms, checks and runbook; tested locally on Keycloak 26.8.2 + Postgres; UAT
   deploy per the runbook. Nothing switched over.
2. **Bank login cutover (UAT).** Token claims: `institution_id` from the user's
   Organization, roles as `user_role`, per-cell audience. Link users to the bank
   database (today bank tables reference `auth_portal.auth_users` ids). Portal login by
   OIDC; portal-api accepts Keycloak tokens next to `ficium-auth` tokens during the
   switch. Bank onboarding creates the Organization and its admins through the
   Keycloak admin API. Realm changes applied by Keycloak's Terraform provider, with
   drift reported.
3. **Staff login cutover.** `ficium-admin` and both admin APIs on realm `ficium-staff`.
4. **Retire `ficium-auth` (done 11 Dec 2026, approved by KJ).** portal-api, the portal and
   both admin sites accept and issue nothing from ficium-auth; Portal DB db/101 renames
   `auth_portal` to `_retired_auth_portal_20261211` (hard drop on/after 2027-01-11) and
   disables its login; the Tunnel routes, `auth-*` hostnames and the rate limit move to
   Keycloak. Then the Railway service, its Doppler project and the repo (archived) go.
   Original plan: Remove its tables from the Portal DB (`auth_portal`),
   the service, and its secrets.
5. **Bank SSO** when a bank asks: an identity provider on that bank's Organization.

Users are test accounts today, so they are recreated rather than migrated with their
password hashes. That stops being true at go-live: steps 2–4 must finish first.

## Preconditions before real users depend on it

- **Neon Launch plan.** Keycloak keeps connections open, so the database never
  suspends: about 182 compute-hours a month against the free plan's 100. On the free
  plan it is suspended around the 17th and **nobody can log in**. Launch also allows
  7 days of point-in-time restore (free: 6 hours).
- **Railway Pro** (Hobby is not suitable for a bank-facing identity service).
- Bootstrap admin replaced by a named admin with MFA; admin console behind Access.
- Login theme matching Ficium's design (Keycloakify), so bank users see Ficium, not
  stock Keycloak.

## Consequences

- One identity system for banks and staff, built on a product bank risk teams know;
  bank SSO becomes configuration.
- Ficium now runs a Java service: about 1 GB RAM, security patches several times a
  year (2–4 hours a month). A late identity patch is exactly what a pen test reports,
  so patch releases are deployed within a week (runbook: Upgrades).
- Cost (2026-12-03 estimate): about $45–65 a month for Prod + UAT, mostly the Neon
  database that never sleeps.
- Until step 4, two identity systems run side by side; portal-api accepts both
  issuers only during the switch.
