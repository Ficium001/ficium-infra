# Ficium Platform — Installation Guide

> **Out of date (Dec 2026).** Steps 3–9 set up `ficium-auth`, RSA JWT keys, Redis and the
> `auth_portal` schema. All four are retired: Keycloak (ficium-identity) is the only identity
> (ADR 0008) and nothing uses Redis. For the self-host stack use README.md, ARCHITECTURE.md,
> `.env.example` and `scripts/generate-secrets.sh`; the Portal DB schema is ficium-portal-api
> `db/baseline`. This guide will be rewritten after go-live.

Complete step-by-step guide to set up the Ficium institution portal platform from scratch.

## Prerequisites

- Python 3.12+
- Node.js 20+
- Git
- Docker + Docker Compose (production)
- A Supabase account
- A Resend account (email delivery)

---

## Repositories

| Repo | Purpose |
|------|---------|
| `ficium` | Client-facing app (ficium.net) |
| `ficium-portal` | Institution portal (portal.ficium.net) |
| `ficium-auth` | In-house auth service |
| `ficium-infra` | Docker Compose + Caddy orchestration |
| `ficium-rating-engine` | Credit scoring engine (Railway) |

---

## Step 1 — Clone repositories

```bash
cd /workspaces

git clone https://github.com/Ficium001/ficium-portal.git
git clone https://github.com/Ficium001/ficium-auth.git
git clone https://github.com/Ficium001/ficium-portal-api.git
git clone https://github.com/Ficium001/ficium-infra.git
git clone https://github.com/Ficium001/ficium-rating-engine.git
```

---

## Step 2 — Supabase project setup

### 2.1 Create project

1. Go to [supabase.com](https://supabase.com)
2. New project → name: `ficium-institution`
3. Region: **Southeast Asia (Singapore)** — `ap-southeast-1`
4. Set a strong database password — save it securely
5. Wait for project to provision (~2 min)

### 2.2 Configure Auth settings

Go to **Authentication → Sign In / Providers → Email**:

| Setting | Value |
|---------|-------|
| Enable email provider | OFF |
| Minimum password length | 12 |
| Password requirements | Letters, numbers and symbols |

Click **Save**.

Go to **Authentication → Policies**:
- Enable sign ups → **OFF**

### 2.3 Get API keys

Go to **Settings → API Keys**:

| Key | Used in |
|-----|---------|
| Publishable key (`sb_publishable_...`) | `ficium-portal` frontend |
| Secret key (`sb_secret_...`) | `ficium-auth`, `ficium-infra` |

Go to **Settings → General**:
- Copy **Project URL** → `https://xxxx.supabase.co`

Go to **Settings → Database → Connection string → Session pooler**:
- Copy the pooler URL → used as `DB_URL`

### 2.4 Set custom JWT secret

Go to **Settings → JWT Keys**:
- Paste your RSA **public key** (generated in Step 4)
- This allows Supabase RLS to validate tokens issued by ficium-auth

---

## Step 3 — Generate platform secrets

Run once on any machine with OpenSSL:

```bash
echo "JWT_SECRET=$(openssl rand -hex 32)"
echo "ENCRYPTION_KEY=$(openssl rand -hex 32)"
echo "REDIS_PASSWORD=$(openssl rand -base64 32 | tr -d '/+=' | head -c 32)"
```

Save all three values — you will need them in every `.env` file.

---

## Step 4 — Generate RSA key pair (ficium-auth)

```bash
cd /workspaces/ficium-auth
pip install cryptography
python scripts/generate_rsa_keys.py
```

Output:
```
JWT_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----
...
-----END PRIVATE KEY-----"

JWT_PUBLIC_KEY="-----BEGIN PUBLIC KEY-----
...
-----END PUBLIC KEY-----"
```

Save both. The **public key** goes into Supabase JWT settings (Step 2.4).

---

## Step 5 — Configure ficium-auth

```bash
cd /workspaces/ficium-auth
cp .env.example .env
```

Edit `.env`:

```env
ENV=development
DEPLOYMENT_MODEL=saas

# Database (use Session pooler URL from Supabase)
DB_URL=postgresql+asyncpg://postgres.[PROJECT-REF]:[PASSWORD]@aws-0-ap-southeast-1.pooler.supabase.com:6543/postgres

# Redis
REDIS_URL=redis://localhost:6379/0
REDIS_PASSWORD=<generated in Step 3>

# JWT (RS256 — from Step 4)
JWT_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----"
JWT_PUBLIC_KEY="-----BEGIN PUBLIC KEY-----\n...\n-----END PUBLIC KEY-----"

# Email
RESEND_API_KEY=re_your_resend_key

# Supabase
SUPABASE_URL=https://[PROJECT-REF].supabase.co
SUPABASE_SERVICE_KEY=sb_secret_...

# Dev settings
SESSION_COOKIE_DOMAIN=localhost
SESSION_COOKIE_SECURE=false
AUTH_PROVIDER=email
```

> **Note:** If your DB password contains special characters (e.g. `@`), URL-encode them:
> `@` → `%40`, `#` → `%23`, `$` → `%24`

---

## Step 6 — Install Redis (development)

```bash
# Ubuntu / Codespaces
curl -fsSL https://packages.redis.io/gpg | sudo gpg --dearmor -o /usr/share/keyrings/redis-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/redis-archive-keyring.gpg] https://packages.redis.io/deb $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/redis.list
sudo apt-get update && sudo apt-get install -y redis

# Start Redis with password
redis-server --daemonize yes --requirepass <REDIS_PASSWORD>

# Verify
redis-cli -a <REDIS_PASSWORD> ping
# Expected: PONG
```

---

## Step 7 — Run database migration

Go to **Supabase → SQL Editor → New query**, paste and run:

```sql
-- =============================================================
-- ficium-auth — Database migration v1
-- Creates auth_portal schema with all tables
-- =============================================================

CREATE SCHEMA IF NOT EXISTS auth_portal;

-- Users
CREATE TABLE auth_portal.auth_users (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    institution_id      UUID NOT NULL,
    email               VARCHAR(255) NOT NULL,
    email_verified      BOOLEAN NOT NULL DEFAULT FALSE,
    password_hash       TEXT NOT NULL,
    role                VARCHAR(50) NOT NULL DEFAULT 'analyst',
    is_active           BOOLEAN NOT NULL DEFAULT TRUE,
    mfa_enabled         BOOLEAN NOT NULL DEFAULT FALSE,
    mfa_secret          TEXT,
    last_login_at       TIMESTAMPTZ,
    last_login_ip       VARCHAR(45),
    failed_attempts     INTEGER NOT NULL DEFAULT 0,
    locked_until        TIMESTAMPTZ,
    password_changed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_auth_users_email UNIQUE (email)
);
CREATE INDEX ix_auth_users_email          ON auth_portal.auth_users (email);
CREATE INDEX ix_auth_users_institution_id ON auth_portal.auth_users (institution_id);

-- Sessions
CREATE TABLE auth_portal.auth_sessions (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id             UUID NOT NULL REFERENCES auth_portal.auth_users(id) ON DELETE CASCADE,
    refresh_token_hash  VARCHAR(64) NOT NULL UNIQUE,
    ip_address          VARCHAR(45),
    user_agent          TEXT,
    device_fingerprint  VARCHAR(64),
    is_active           BOOLEAN NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_used_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at          TIMESTAMPTZ NOT NULL,
    revoked_at          TIMESTAMPTZ,
    revoke_reason       VARCHAR(100)
);
CREATE INDEX ix_auth_sessions_user_id            ON auth_portal.auth_sessions (user_id);
CREATE INDEX ix_auth_sessions_refresh_token_hash ON auth_portal.auth_sessions (refresh_token_hash);
CREATE INDEX ix_auth_sessions_expires_at         ON auth_portal.auth_sessions (expires_at);

-- MFA backup codes
CREATE TABLE auth_portal.mfa_backup_codes (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id    UUID NOT NULL REFERENCES auth_portal.auth_users(id) ON DELETE CASCADE,
    code_hash  VARCHAR(64) NOT NULL,
    used_at    TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX ix_mfa_backup_codes_user_id ON auth_portal.mfa_backup_codes (user_id);

-- Password reset tokens
CREATE TABLE auth_portal.password_reset_tokens (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id    UUID NOT NULL REFERENCES auth_portal.auth_users(id) ON DELETE CASCADE,
    token_hash VARCHAR(64) NOT NULL UNIQUE,
    used       BOOLEAN NOT NULL DEFAULT FALSE,
    ip_address VARCHAR(45),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ NOT NULL,
    used_at    TIMESTAMPTZ
);
CREATE INDEX ix_pwd_reset_token_hash ON auth_portal.password_reset_tokens (token_hash);
CREATE INDEX ix_pwd_reset_user_id    ON auth_portal.password_reset_tokens (user_id);

-- Email verification tokens
CREATE TABLE auth_portal.email_verification_tokens (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id    UUID NOT NULL REFERENCES auth_portal.auth_users(id) ON DELETE CASCADE,
    token_hash VARCHAR(64) NOT NULL UNIQUE,
    used       BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ NOT NULL
);
CREATE INDEX ix_email_verify_token_hash ON auth_portal.email_verification_tokens (token_hash);

-- IP allowlist
CREATE TABLE auth_portal.ip_allowlist (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    institution_id UUID NOT NULL,
    cidr           VARCHAR(50) NOT NULL,
    label          VARCHAR(100),
    created_by     UUID NOT NULL,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX ix_ip_allowlist_institution_id ON auth_portal.ip_allowlist (institution_id);

-- Audit log (append-only, WORM compliant)
CREATE TABLE auth_portal.auth_audit_events (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id        UUID REFERENCES auth_portal.auth_users(id) ON DELETE SET NULL,
    institution_id UUID,
    event_type     VARCHAR(50) NOT NULL,
    outcome        VARCHAR(20) NOT NULL,
    ip_address     VARCHAR(45),
    user_agent     TEXT,
    event_metadata JSONB,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX ix_auth_audit_user_id        ON auth_portal.auth_audit_events (user_id);
CREATE INDEX ix_auth_audit_institution_id ON auth_portal.auth_audit_events (institution_id);
CREATE INDEX ix_auth_audit_created_at     ON auth_portal.auth_audit_events (created_at);
CREATE INDEX ix_auth_audit_event_type     ON auth_portal.auth_audit_events (event_type);

-- WORM: prevent updates and deletes on audit log
CREATE RULE no_update_audit AS ON UPDATE TO auth_portal.auth_audit_events DO INSTEAD NOTHING;
CREATE RULE no_delete_audit AS ON DELETE TO auth_portal.auth_audit_events DO INSTEAD NOTHING;

-- updated_at trigger
CREATE OR REPLACE FUNCTION auth_portal.set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_auth_users_updated_at
    BEFORE UPDATE ON auth_portal.auth_users
    FOR EACH ROW EXECUTE FUNCTION auth_portal.set_updated_at();

-- RLS (service role bypasses, all other roles blocked)
ALTER TABLE auth_portal.auth_users                ENABLE ROW LEVEL SECURITY;
ALTER TABLE auth_portal.auth_sessions             ENABLE ROW LEVEL SECURITY;
ALTER TABLE auth_portal.mfa_backup_codes          ENABLE ROW LEVEL SECURITY;
ALTER TABLE auth_portal.password_reset_tokens     ENABLE ROW LEVEL SECURITY;
ALTER TABLE auth_portal.email_verification_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE auth_portal.ip_allowlist              ENABLE ROW LEVEL SECURITY;
ALTER TABLE auth_portal.auth_audit_events         ENABLE ROW LEVEL SECURITY;

SELECT 'auth_portal schema created successfully' AS result;
```

Expected result: `auth_portal schema created successfully`

---

## Step 8 — Run institution schema migration

Go to **Supabase → SQL Editor → New query**, paste and run:

```sql
-- =============================================================
-- ficium-institution — Institution schema migration v1
-- =============================================================

CREATE SCHEMA IF NOT EXISTS institution;

-- Institutions
CREATE TABLE institution.institutions (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name                  VARCHAR(150) NOT NULL,
    legal_name            VARCHAR(150) NOT NULL,
    institution_type      VARCHAR(50) NOT NULL,
    reg_number            VARCHAR(40),
    regulator             VARCHAR(100),
    country               VARCHAR(3) NOT NULL,
    website               VARCHAR(255),
    deployment_model      VARCHAR(20) NOT NULL DEFAULT 'saas',
    modules               TEXT[] NOT NULL DEFAULT '{"marketplace"}',
    onboarding_stage      VARCHAR(50) NOT NULL DEFAULT 'registered',
    compliance_status     VARCHAR(30) NOT NULL DEFAULT 'not_submitted',
    compliance_notes      TEXT,
    approved              BOOLEAN NOT NULL DEFAULT FALSE,
    approved_at           TIMESTAMPTZ,
    suspended_at          TIMESTAMPTZ,
    suspension_reason     TEXT,
    primary_contact_name  VARCHAR(150),
    primary_contact_email VARCHAR(255),
    primary_contact_phone VARCHAR(20),
    created_at            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Institution members
CREATE TABLE institution.institution_members (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    institution_id   UUID NOT NULL REFERENCES institution.institutions(id) ON DELETE CASCADE,
    auth_user_id     UUID NOT NULL,
    email            VARCHAR(255) NOT NULL,
    full_name        VARCHAR(150),
    role             VARCHAR(50) NOT NULL DEFAULT 'analyst',
    is_primary_admin BOOLEAN NOT NULL DEFAULT FALSE,
    active           BOOLEAN NOT NULL DEFAULT TRUE,
    invited_by       UUID,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX ix_institutions_approved  ON institution.institutions (approved);
CREATE INDEX ix_members_auth_user_id   ON institution.institution_members (auth_user_id);
CREATE INDEX ix_members_institution_id ON institution.institution_members (institution_id);

-- updated_at trigger
CREATE OR REPLACE FUNCTION institution.set_updated_at()
RETURNS TRIGGER AS $$
BEGIN NEW.updated_at = NOW(); RETURN NEW; END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_institutions_updated_at
    BEFORE UPDATE ON institution.institutions
    FOR EACH ROW EXECUTE FUNCTION institution.set_updated_at();

-- RLS (service role bypasses, all other roles blocked)
ALTER TABLE institution.institutions        ENABLE ROW LEVEL SECURITY;
ALTER TABLE institution.institution_members ENABLE ROW LEVEL SECURITY;

SELECT 'institution schema created successfully' AS result;
```

Expected result: `institution schema created successfully`

---

## Step 9 — Install and start ficium-auth

```bash
cd /workspaces/ficium-auth
pip install -r requirements.txt
python -m src.main
```

Expected output:
```json
{"event": "ficium_auth_starting", "env": "development", "version": "1.0.0"}
{"event": "ficium_auth_ready"}
```

### Verify health

```bash
curl http://localhost:8000/health
```

Expected:
```json
{"status":"healthy","version":"1.0.0","checks":{"database":true,"redis":true}}
```

---

## Step 10 — Configure ficium-infra

```bash
cd /workspaces/ficium-infra
cp .env.example .env
```

Edit `.env`:

```env
ENV=production
DOMAIN=portal.ficium.net
DEPLOYMENT_MODEL=saas

DB_URL=postgresql://postgres.[PROJECT-REF]:[PASSWORD]@aws-0-ap-southeast-1.pooler.supabase.com:6543/postgres
REDIS_PASSWORD=<generated in Step 3>
JWT_SECRET=<generated in Step 3>
ENCRYPTION_KEY=<generated in Step 3>

SUPABASE_URL=https://[PROJECT-REF].supabase.co
SUPABASE_SERVICE_KEY=sb_secret_...
SUPABASE_PUBLISHABLE_KEY=sb_publishable_...

RATING_ENGINE_URL=https://ficium-rating-engine-production.up.railway.app
RATING_ENGINE_API_KEY=

STORAGE_PROVIDER=supabase
SMTP_FROM=portal@ficium.net
```

---

## Step 11 — Configure ficium-portal

```bash
cd /workspaces/ficium-portal
cp .env.example .env.local
```

Edit `.env.local`:

```env
VITE_SUPABASE_URL=https://[PROJECT-REF].supabase.co
VITE_SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
VITE_AUTH_SERVICE_URL=http://localhost:8000
```

Install and run:

```bash
npm install
npm run dev
```

---

## Step 12 — Production deploy

```bash
cd /workspaces/ficium-infra

# Generate secrets (if not done)
./scripts/generate-secrets.sh

# Deploy all services
./scripts/deploy.sh
```

Point DNS:
```
portal.ficium.net → your server IP (A record)
```

Caddy auto-provisions SSL via Let's Encrypt.

---

## Step 13 — Verify production

```bash
curl https://portal.ficium.net/health
# {"status":"healthy",...}

curl https://portal.ficium.net/auth/health
# {"status":"healthy",...}
```

---

## Deployment models

### SaaS (default)
No changes — use the config above.

### PaaS (bank hosts on their cloud)
```env
AUTH_PROVIDER=saml
SAML_METADATA_URL=https://bank.com/saml/metadata
DB_URL=postgresql://...<bank's postgres>
```

### On-premise (client data in the bank's own database)
Nothing of this stack. The bank uses Ficium's portal and runs one small program, the connector,
beside its Oracle, PostgreSQL, SQL Server or MySQL database:
[ADR 0010](docs/adr/0010-on-premise-banks-keep-their-clients-data.md).

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `Network is unreachable` on DB | Port 5432 blocked | Use Session pooler (port 6543) |
| `%40` in DB URL | `@` in password | URL-encode special chars |
| Redis `PONG` but health fails | Wrong password in `.env` | Check `REDIS_PASSWORD` matches startup password |
| `metadata reserved` SQLAlchemy error | Reserved column name | Use `event_metadata` instead |
| `secrets` pip error | stdlib module | Remove from `requirements.txt` |
| Supabase JWT rejected | Public key not set | Settings → JWT Keys → paste RSA public key |
| `institutions` table 404 | Institution schema not created | Run Step 8 migration first |
| IPv6 connection error | Codespaces is IPv4 only | Use Session pooler (aws-1-ap-southeast-1.pooler.supabase.com:5432) |

---

## Security checklist (pre-launch)

- [ ] RSA keys generated and public key in Supabase
- [ ] All secrets generated with `generate-secrets.sh`
- [ ] `.env` files not committed to git
- [ ] Redis password set
- [ ] Supabase email provider disabled
- [ ] RLS enabled on all auth_portal tables
- [ ] Resend API key configured
- [ ] HTTPS enforced (Caddy handles this)
- [ ] Session cookie `Secure=true` in production
- [ ] MFA enforced for all institution users (set `MFA_REQUIRED=true`)
- [ ] Rotate secrets every 90 days (FSC compliance)
