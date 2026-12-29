# Backups

Every night at 02:17 Mauritius time, each database and every uploaded file is copied, encrypted
and stored off-site.
On the 2nd of each month, the newest backup of each database is restored into a throwaway
Postgres and checked, and every backed-up file is checked against its checksum. Both are GitHub
Actions in this repo. Until `BACKUPS_ENABLED` is `true` both **fail**, on purpose: no backup must
never look like a good one.

| Database | Where | Restore check (tables present, not empty) |
| --- | --- | --- |
| portal | Supabase `egwobcajdlragubtkpqp` | `ops.schema_migration` |
| app | Supabase `wixfhjlsjkiwfvqewvmt` | `admin.platform_config` |
| app-admin, portal-admin | Neon `summer-heart-62588363` | `meta.schema_migration`, `iam.admin_user` |
| keycloak | Neon `little-band-65915797` | `realm`, `user_entity` |

| Files | Where | Restore check |
| --- | --- | --- |
| app-files | Supabase `wixfhjlsjkiwfvqewvmt`, buckets `kyc-documents`, `documents` | every file matches its checksum |
| portal-files | Supabase `egwobcajdlragubtkpqp`, bucket `institution-docs` | every file matches its checksum |

A new storage bucket is not picked up by itself: add it to `buckets` in `db-backup.yml`.
Each night is a full copy, held in the runner's memory while it is encrypted. The job fails if a
bucket no longer fits (about 7 GB); switch to incremental copies before then.

## How it is protected

- `pg_dump | age | R2` (files: memory, then `age`, then R2): plaintext never touches a disk; the bucket only ever holds encrypted
  bytes, plus a SHA-256 of them.
- Encrypted to two age public keys: an **offline key** only KJ holds (the real restore key) and
  a **restore-test key** kept only in the GitHub environment `restore-test`.
- The bucket (`ficium-backups-<env>`, Terraform) is private, in a different region from the
  databases, and deletes objects after 35 days. So a client's erased documents remain in encrypted
  backups for up to 35 days: the retention and erasure policy must say so.
- Separate R2 tokens: the nightly job can write, the restore test can only read.
- Trade-off, stated plainly: someone holding both the `restore-test` environment's secrets and
  its R2 read token could read backups. Keep that environment limited to KJ; rotate its key if
  anyone else ever gets repository admin.

## Set-up (KJ, once per environment)

Every value lives in Doppler and reaches GitHub only through a Doppler sync (SECRETS_REGISTRY.md
rule 1). Two Doppler projects, because the two jobs must not see each other's secrets:

| Doppler project / config | Syncs to (ficium-infra, GitHub environment) | Holds |
| --- | --- | --- |
| `ficium-backups` / `uat` | `backups` | write token, database logins |
| `ficium-backups-restore` / `uat` | `restore-test` | read-only token, restore-test key |

1. **Bucket**: Actions → *Terraform plan / apply (Cloudflare)* → Run workflow, stack `envs/uat`. Creates
   `ficium-backups-uat` (private, 35-day expiry).
2. **Keys**, on your own machine: `age-keygen -o ficium-backup-offline.key` and
   `age-keygen -o ficium-backup-restore-test.key`. Each prints its public key (`age1...`).
   The offline key is the real restore key: password manager and paper only, **never Doppler
   or GitHub**.
3. **R2 tokens** (Cloudflare → R2 → Manage API tokens), both for this bucket only:
   *Object Read & Write* (nightly job) and *Object Read only* (restore test).
4. **Doppler `ficium-backups` / `uat`**:
   - `BACKUPS_ENABLED` = `false` for now
   - `BACKUP_AGE_RECIPIENTS` = both public keys, one space between
   - `R2_BACKUP_BUCKET` = `ficium-backups-uat`
   - `R2_BACKUP_ENDPOINT` = `https://<account id>.r2.cloudflarestorage.com`
   - `R2_BACKUP_ACCESS_KEY_ID`, `R2_BACKUP_SECRET_ACCESS_KEY` (read & write token)
   - `BACKUP_URL_PORTAL`, `BACKUP_URL_APP`, `BACKUP_URL_APP_ADMIN`, `BACKUP_URL_PORTAL_ADMIN`,
     `BACKUP_URL_KEYCLOAK`: one connection string per database, with an owner login so the dump
     sees past row-level security. Supabase: the **session pooler** string (port 5432; GitHub
     runners have no IPv6). Neon: the direct (non-pooled) string.
   - `BACKUP_FILES_APP_ACCESS_KEY_ID`, `BACKUP_FILES_APP_SECRET_ACCESS_KEY` and
     `BACKUP_FILES_PORTAL_ACCESS_KEY_ID`, `BACKUP_FILES_PORTAL_SECRET_ACCESS_KEY`: Supabase →
     each project → Storage → S3 → enable the S3 protocol, then New access key. These keys can
     read and write every bucket in the project and skip row-level security, so they live here only.
5. **Doppler `ficium-backups-restore` / `uat`**:
   - `BACKUPS_ENABLED` = `false` for now
   - `R2_BACKUP_BUCKET`, `R2_BACKUP_ENDPOINT` (same as above)
   - `R2_BACKUP_READ_ACCESS_KEY_ID`, `R2_BACKUP_READ_SECRET_ACCESS_KEY` (read-only token)
   - `BACKUP_AGE_IDENTITY` = the whole content of `ficium-backup-restore-test.key`
6. **Syncs**: in each project, Integrations → GitHub → repository `ficium-infra`, sync target
   *Environment*, `backups` and `restore-test` respectively. Then delete both key files from
   the laptop's working folder (the offline one is in the password manager).
7. **Turn on**: `BACKUPS_ENABLED` = `true` in both configs. Actions → *Backup* → Run
   workflow; once green, *Restore test* → Run workflow.

## Restoring for real

```bash
aws s3 cp --endpoint-url "$R2_ENDPOINT" s3://ficium-backups-uat/portal/2026/12/11/portal-<ts>.dump.age .
age -d -i ficium-backup-offline.key portal-<ts>.dump.age | pg_restore --dbname "$TARGET_URL" --no-owner
```

Files: decrypt the same way and unpack; `files/<bucket>/<path>` goes back to the same bucket and path.

```bash
age -d -i ficium-backup-offline.key app-files-<ts>.tar.age | tar -xf - && sha256sum -c MANIFEST.sha256
```

Restore into a new database first, check it, then switch. Never restore over a live database.
