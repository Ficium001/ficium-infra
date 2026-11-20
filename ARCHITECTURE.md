# Ficium Infra — Architecture

_Last updated: 24 June 2026_

> **Superseded direction (20 Nov 2026):** this page describes the June 2026
> single-stack topology. The agreed target is one cell per bank; see
> [docs/architecture/TARGET_ARCHITECTURE.md](docs/architecture/TARGET_ARCHITECTURE.md).
> Known gaps in what is described below: no `ficium-portal/Dockerfile`, no
> Postgres service in `docker-compose.yml`, no rating engine service, and no
> SAML/LDAP provider in `ficium-auth`.

The orchestration layer for self-hosted Ficium deployments (client-cloud and
on-prem). It composes the portal, auth, and API services behind a single Caddy
reverse proxy with TLS, on an isolated Docker network. In SaaS mode the services
run on Vercel/Railway and this repo is not used; its reason to exist is the
**lift-and-shift** deployments where everything runs inside the client's network.

---

## 1. Deployment topology

```
                          Internet
                             │  443 (TLS, auto-managed by Caddy)
                             ▼
                ┌──────────────────────────────┐
                │   Caddy  (portal.ficium.net)  │   network: dmz
                │   reverse proxy + TLS          │
                └───┬───────┬───────┬───────────┘
        /           │  /auth/* │ /api/*   │ /scoring/*
        ▼           ▼          ▼          ▼
   ┌─────────┐ ┌──────────┐ ┌────────┐ ┌────────────────────┐
   │ portal  │ │  auth    │ │  api   │ │ rating-engine       │
   │ (SPA)   │ │ (FastAPI)│ │(FastAPI)│ │ (internal/Railway) │
   └─────────┘ └────┬─────┘ └───┬────┘ └────────────────────┘
                    │           │            network: internal
                    ▼           ▼
              ┌──────────┐ ┌──────────┐
              │  redis   │ │   db     │
              │ (7.2)    │ │ Postgres │
              └──────────┘ └──────────┘

  Networks:  dmz (Caddy + public-facing)   ·   internal (data tier, no ingress)
  Containers: ficium_caddy, ficium_portal, auth (2 replicas), api (2 replicas),
              ficium_redis, ficium_db   (+ optional prometheus/grafana, commented)
```

Caddy is the only container with public ingress; `db` and `redis` sit on the
`internal` network with no exposed ports. The data tier is unreachable from
outside the compose network — defence in depth for a bank deployment.

---

## 2. Deployment models

| Model | Auth provider | Database | How |
|-------|---------------|----------|-----|
| SaaS | password (ficium-auth) | Supabase | not this repo — Vercel/Railway |
| Client cloud (PaaS) | SAML | bank-managed Postgres | `AUTH_PROVIDER=saml`, set `DB_URL` |
| On-prem | LDAP | local Postgres container | `AUTH_PROVIDER=ldap`, local `db` |

The same compose file serves both self-hosted models; the model is selected by
environment, not by editing the topology.

---

## 3. Operational flow

```bash
./scripts/generate-secrets.sh     # keys, DB creds, session secrets
cp .env.example .env              # fill values (provider, DB_URL, domains)
./scripts/deploy.sh               # bring the stack up behind Caddy
```

`docker-compose.override.yml` carries local/dev adjustments;
`docker-compose.yml` is the production topology. Observability (Prometheus +
Grafana) is scaffolded but commented — enabling it is the recommended next step
(observability is the platform's top-rated architecture gap).

---

## 4. Notes
- TLS certificates are issued and renewed automatically by Caddy.
- No database schema is owned here — the data tier hosts the Postgres that the
  Portal migrations are applied to (see `ficium-portal` / `ficium-portal-api`).
