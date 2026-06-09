#!/bin/bash
# =============================================================
# Ficium Platform — Backup Script
# Daily automated backup — DB + Redis
# Run via cron: 0 2 * * * /path/to/backup.sh
# =============================================================

set -euo pipefail

source "$(dirname "$0")/../.env"

BACKUP_DIR="/backups/ficium/$(date +%Y/%m/%d)"
mkdir -p "$BACKUP_DIR"

# Postgres backup
log "Backing up Postgres..."
pg_dump "$DB_URL" | gzip > "$BACKUP_DIR/postgres_$(date +%H%M%S).sql.gz"

# Redis backup
log "Backing up Redis..."
docker exec ficium_redis redis-cli -a "$REDIS_PASSWORD" BGSAVE
sleep 5
docker cp ficium_redis:/data/dump.rdb "$BACKUP_DIR/redis_$(date +%H%M%S).rdb"

# Encrypt backups
for f in "$BACKUP_DIR"/*; do
  openssl enc -aes-256-cbc -salt -pbkdf2 \
    -in "$f" -out "$f.enc" \
    -pass env:ENCRYPTION_KEY
  rm "$f"
done

# Retain 30 days
find /backups/ficium -name "*.enc" -mtime +30 -delete

echo "Backup complete: $BACKUP_DIR"
