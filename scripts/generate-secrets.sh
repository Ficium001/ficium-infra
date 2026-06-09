#!/bin/bash
# =============================================================
# Ficium Platform — Secret Generator
# Generates cryptographically secure secrets for .env
# Usage: ./scripts/generate-secrets.sh
# =============================================================

set -euo pipefail

echo "# Generated secrets — $(date)"
echo "# Add these to your .env file"
echo ""
echo "JWT_SECRET=$(openssl rand -hex 32)"
echo "ENCRYPTION_KEY=$(openssl rand -hex 32)"
echo "REDIS_PASSWORD=$(openssl rand -base64 32 | tr -d '/+=' | head -c 32)"
echo ""
echo "# Rotate these every 90 days per FSC compliance"
