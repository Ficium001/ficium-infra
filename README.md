# Ficium Infra

Orchestration layer for the Ficium institution portal platform.

## Architecture

```
portal.ficium.net (Caddy)
  ├── /          → ficium-portal  (React SPA)
  ├── /auth/*    → ficium-auth    (FastAPI auth service)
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
| auth               | 8000            | Authentication service     |
| api                | 8001            | Business logic API         |
| redis              | 6379            | Sessions, cache, rate limit |

## Security

- TLS 1.2+ only, HTTP/3 enabled
- All inter-service traffic on isolated internal Docker network
- No service exposed externally except Caddy
- HSTS, CSP, X-Frame-Options enforced at proxy level
- Rate limiting: 20 req/min on auth, 200 req/min on API
- Secrets never in version control

## Secrets

Every secret the platform uses, where it lives in Doppler, and how to rotate it: [docs/SECRETS_REGISTRY.md](docs/SECRETS_REGISTRY.md). Names only, never values.
