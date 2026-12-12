#!/bin/bash
# =============================================================
# Ficium Platform — Deployment Script
# Zero-downtime rolling deploy
# Usage: ./scripts/deploy.sh [service]
# =============================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
LOG_FILE="$ROOT_DIR/logs/deploy_$(date +%Y%m%d_%H%M%S).log"

mkdir -p "$ROOT_DIR/logs"

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG_FILE"; }
error() { log "ERROR: $*"; exit 1; }

# ── Validate environment ───────────────────────────────────────
[ -f "$ROOT_DIR/.env" ] || error ".env file not found. Copy .env.example and fill in values."
source "$ROOT_DIR/.env"

[ -z "${DB_URL:-}" ]            && error "DB_URL not set"
[ -z "${ENCRYPTION_KEY:-}" ]    && error "ENCRYPTION_KEY not set"
[ -z "${KC_DB_PASSWORD:-}" ]    && error "KC_DB_PASSWORD not set"
[ -z "${KEYCLOAK_ISSUER:-}" ]   && error "KEYCLOAK_ISSUER not set"

log "Starting Ficium Platform deployment — ENV=$ENV DOMAIN=$DOMAIN"

SERVICE="${1:-all}"

# ── Pull latest images ─────────────────────────────────────────
log "Pulling latest images..."
docker compose pull --quiet 2>&1 | tee -a "$LOG_FILE" || true

# ── Build services ─────────────────────────────────────────────
log "Building services..."
if [ "$SERVICE" = "all" ]; then
  docker compose build --no-cache 2>&1 | tee -a "$LOG_FILE"
else
  docker compose build --no-cache "$SERVICE" 2>&1 | tee -a "$LOG_FILE"
fi

# ── Rolling deploy (zero downtime) ────────────────────────────
log "Deploying services..."
if [ "$SERVICE" = "all" ]; then
  # Identity first: the API refuses every request until Keycloak answers.
  # --wait returns once its healthcheck (/health/ready) passes.
  docker compose up -d --wait identity

  # API service
  docker compose up -d --no-deps api
  log "Waiting for API service..."
  sleep 10

  # Portal
  docker compose up -d --no-deps portal

  # Caddy last (traffic switch)
  docker compose up -d --no-deps caddy
else
  docker compose up -d --no-deps "$SERVICE"
fi

# ── Health checks ──────────────────────────────────────────────
log "Running health checks..."
sleep 5

check_health() {
  local url=$1
  local name=$2
  if curl -sf "$url" > /dev/null 2>&1; then
    log "✓ $name healthy"
  else
    error "$name health check failed at $url"
  fi
}

check_health "https://$DOMAIN/health"      "Caddy"
# The API publishes no host port, so ask Compose for its healthcheck result.
for svc in identity api; do
  docker compose ps --format '{{.Service}} {{.Health}}' "$svc" | grep -q " healthy" \
    && log "✓ $svc healthy" || error "$svc is not healthy (docker compose ps $svc)"
done

# ── Cleanup old images ─────────────────────────────────────────
log "Cleaning up old images..."
docker image prune -f 2>&1 | tee -a "$LOG_FILE" || true

log "Deployment complete ✓"
