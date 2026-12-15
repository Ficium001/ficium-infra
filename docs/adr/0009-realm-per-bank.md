# 0009 — One Keycloak realm per bank

- Status: Accepted
- Date: 2026-12-14
- Decided by: KJ
- Supersedes: the "Realms" row of [0008](0008-keycloak-identity.md) (one realm `ficium`, one
  Organization per bank). The rest of 0008 holds.

## Context

Banks must set their own sign-in security: password rules (length, character classes,
history, expiry), lockout, the second factor, and session timeouts. Keycloak applies all of
these per realm. Organizations (0008) share their realm's settings, so with one realm a
bank's change would apply to every bank. Banks and the regulator also expect their users held
separately (0001), and a bank's IT may want its own identity provider (0008 step 5), which is
naturally a per-realm setting.

## Decision

Every bank gets its own realm, `bank-<slug>`, created from one template when Ficium provisions
the bank. The realm `ficium` stops holding bank users once ABSA has moved (test users only,
recreated, not migrated). `ficium-staff` and `master` are unchanged.

| | |
|---|---|
| Template | `ficium-portal-api/app/core/keycloak/bank_realm.json` (portal-api is the only code that creates bank realms): today's `ficium` realm (bank browser flow with required OTP and `amr`, brute-force lockout, 5 min tokens, refresh-token rotation, events 90 days, no self-registration, clients `ficium-portal` and `ficium-provisioner`), with Ficium's floor as the defaults. |
| Who creates realms | portal-api, through a master-realm service client `ficium-realm-admin` that may only create realms (Keycloak makes the creator an admin of the realm it creates, and of nothing else). Its secret is in Doppler and used for nothing but provisioning. |
| Per-realm clients | `ficium-portal` (confidential, Worker sign-in) and `ficium-provisioner` (manage-users + view-events). Their secrets are derived, not stored: `HMAC-SHA256(root secret, realm)`. The Worker and portal-api hold only the roots (Doppler), so a leaked realm secret exposes one bank, and no per-bank secret needs storing. |
| Sign-in address | One per bank, by subdomain (0001): `absa.portal.ficium.net` (UAT `absa.portal-uat.ficium.net`), one Workers custom domain per bank, whose DNS record and certificate Cloudflare creates free (decided 2026-12-15). Once onboarding is frequent: one wildcard route and Advanced Certificate Manager (about $10/month), or portal-api adding the custom domain at provisioning. The Worker reads the bank from the hostname and sends the user to that bank's realm. No email lookup before sign-in, so nobody can discover which bank an address belongs to. |
| Token check | The realm is named by the portal address the request comes from (its Origin), never by the token: portal-api never reads a token body before its signature is checked. The token must be signed by that realm and carry its exact issuer, and the realm must be the member's own bank's (`institution.keycloak_realm`). A login from one bank's realm can never act in another bank, even with a matching `sub`. |
| Bank security settings | Setup › Security in the portal: password length / upper / lower / digit / special / history / expiry, lockout after N failures, second factor (authenticator app, passkey, or either; never none), idle timeout and maximum session. Ficium's floor is a minimum a bank can only tighten. Every change needs a second person (locked four-eyes), is audited, and is applied to the bank's realm by portal-api after approval. |

### Ficium's floor (a bank can only make these stricter)

Password at least 12 characters, not the username or email, last 5 not reused; lockout after
at most 10 failures; a second factor always required; session idle at most 30 minutes and at
most 10 hours long. A new bank starts at these values, with the 5-minute idle sign-out the
portal already had.

## Consequences

- Each bank's sign-in rules, users and (later) identity provider are fully separate.
- Scale: Keycloak handles tens of realms well; several hundred slow its admin console and
  start-up. At that point realms move to one Keycloak per cell (0001), which this layout
  allows without changing the APIs (they already verify per realm).
- Provisioning a bank now also creates a realm, its clients and its admins; it must be
  idempotent and leave no half-made realm (realm deleted if a later step fails).
- The admin sites (`ficium-staff`) are unchanged.
