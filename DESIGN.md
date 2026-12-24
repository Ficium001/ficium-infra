# Ficium Infra — Design Document

_Last updated: 24 June 2026_

## 1. Why a dedicated infra repo
SaaS runs on managed platforms (Vercel/Railway), but client-cloud
banks need the whole stack inside their own network (on-premise banks do not: ADR 0010). This repo packages that:
one `docker-compose` topology, one reverse proxy, environment-selected auth and
database — so a self-hosted deployment is a config exercise, not a re-architecture.

## 2. One proxy, two networks
Caddy terminates TLS and is the sole ingress (`dmz` network). Application and
data tiers sit on an `internal` network with no exposed ports. This keeps the
attack surface to a single front door and makes the data tier physically
unreachable from outside the compose network.

## 3. Environment-selected deployment model
The SaaS/PaaS distinction is expressed entirely through environment
(`AUTH_PROVIDER`, `DB_URL`, domains), not through divergent compose files. One
artifact, two deployments — the same lift-and-shift principle the API layer
follows, applied to orchestration.

## 4. Path-based routing
A single hostname (`portal.ficium.net`) fronts everything; Caddy routes `/`,
`/auth/*`, `/api/*`, `/scoring/*` to the right service. One certificate, one
DNS record, clean service boundaries.

## 5. Secrets are generated, not committed
`scripts/generate-secrets.sh` produces signing keys and credentials at deploy
time; nothing sensitive lives in the repo. CI elsewhere enforces secret scanning.

## Open items
- Enable the scaffolded Prometheus + Grafana stack (top architecture gap:
  observability).
- Add healthcheck/restart policies per service to match the Railway setup.
