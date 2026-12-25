# Ficium Infra

Orchestration layer for the Ficium institution portal platform.

**Target architecture (agreed Nov 2026):** one cell per bank (own API, database
and key), segregated admin, a shared marketplace hub, everything API-driven and
portable. See [docs/architecture/TARGET_ARCHITECTURE.md](docs/architecture/TARGET_ARCHITECTURE.md)
and the decision records in [docs/adr/](docs/adr/README.md).

> **Status, 20 Nov 2026:** the self-hosted stack below does not start yet.
> `docker-compose.yml` builds `ficium-portal/Dockerfile`, which does not exist;
> there is no Postgres service for the on-prem model; the rating engine is not
> included; and `AUTH_PROVIDER=saml|ldap` are configuration fields only, with no
> provider implemented in `ficium-auth`. The gap list is in the target
> architecture, section 9.

## Architecture

```
portal.ficium.net (Caddy)
  ├── /          → ficium-portal  (React SPA)
  ├── /realms/*  → identity       (Keycloak, ficium-identity)
  ├── /api/*     → ficium-portal-api (FastAPI business logic)
  └── /scoring/* → ficium-rating-engine (Railway / internal)
```

## Quick start

```bash
# 1. Generate secrets
./scripts/generate-secrets.sh

# 2. Configure environment
cp .env.example .env
# Fill in values

# 3. Deploy
./scripts/deploy.sh
```

## Delivery to UAT and production

How a merge in an app repository reaches UAT, how to go back, and which keys it needs: [docs/PIPELINE.md](docs/PIPELINE.md).

## Deployment models

| Model    | Command                              |
|----------|--------------------------------------|
| SaaS     | `./scripts/deploy.sh`                |
| PaaS     | Set AUTH_PROVIDER=saml + bank DB_URL |
| On-prem  | Set AUTH_PROVIDER=ldap + local DB    |

## Services

| Service            | Port (internal) | Purpose                    |
|--------------------|-----------------|----------------------------|
| caddy              | 80/443          | Reverse proxy, TLS, headers |
| portal             | 80              | React SPA                  |
| identity           | 8080            | Keycloak (sign-in, MFA)    |
| api                | 8001            | Business logic API         |

## Security

- TLS 1.2+ only, HTTP/3 enabled
- All inter-service traffic on isolated internal Docker network
- No service exposed externally except Caddy
- HSTS, CSP, X-Frame-Options enforced at proxy level
- Rate limiting: 20 req/min on auth, 200 req/min on API
- Secrets never in version control

## Secrets

Every secret the platform uses, where it lives in Doppler, and how to rotate it: [docs/SECRETS_REGISTRY.md](docs/SECRETS_REGISTRY.md). Names only, never values.
