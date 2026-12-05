# 0003 — Shared identity, one token audience per cell

- Status: Accepted; identity service part superseded by [0008](0008-keycloak-identity.md)
- Date: 2026-11-20
- Decided by: KJ

## Context

With a cell per bank (0001), each cell must accept only its own bank's users,
even if the edge misroutes a request. Bank users already sign in through
`ficium-auth`; borrowers use Supabase Auth. Banks will ask for single sign-on
(SAML, LDAP/AD); `ficium-auth` has config fields for these but no
implementation.

## Decision

- One identity service for banks and staff. Portal tokens carry
  `aud=bank-<id>` and the bank's `institution_id`; a cell rejects any other
  audience or institution.
- Every API verifies short-lived JWTs against published keys (JWKS) and does
  not depend on who issued them.
- Borrowers stay on Supabase Auth for now (asymmetric JWTs, same verification).
- Bank SSO goes through a standard broker (Keycloak) in front of the identity
  service. SAML/LDAP is not hand-written.

## Consequences

- A misrouted request fails closed at the cell.
- Changing an identity provider later changes configuration, not APIs.
- `ficium-auth` must issue per-cell audiences, and its tables leave the bank
  databases (bank tables currently reference `auth_portal` directly).
- Until SSO is brokered, the self-hosted docs must not claim SAML/LDAP support.
