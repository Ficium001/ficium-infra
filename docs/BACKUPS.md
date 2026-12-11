# Database backups

Every night at 02:17 Mauritius time, each database is dumped, encrypted and stored off-site.
On the 2nd of each month, the newest backup of each database is restored into a throwaway
Postgres and checked. Both are GitHub Actions in this repo; both are off until `BACKUPS_ENABLED`
is `true`.

| Database | Where | Restore check (tables present, not empty) |
| --- | --- | --- |
| portal | Supabase `egwobcajdlragubtkpqp` | `ops.schema_migration` |
| app | Supabase `wixfhjlsjkiwfvqewvmt` | `admin.platform_config` |
| app-admin, portal-admin | Neon `summer-heart-62588363` | `meta.schema_migration`, `iam.admin_user` |
| keycloak | Neon `little-band-65915797` | `realm`, `user_entity` |

## How it is protected

- `pg_dump | age | R2`: plaintext never touches a disk; the bucket only ever holds encrypted
  bytes, plus a SHA-256 of them.
- Encrypted to two age public keys: an **offline key** only KJ holds (the real restore key) and
  a **restore-test key** kept only in the GitHub environment `restore-test`.
- The bucket (`ficium-backups-<env>`, Terraform) is private, in a different region from the
  databases, and deletes objects after 35 days.
- Separate R2 tokens: the nightly job can write, the restore test can only read.
- Trade-off, stated plainly: someone holding both the `restore-test` environment's secrets and
  its R2 read token could read backups. Keep that environment limited to KJ; rotate its key if
  anyone else ever gets repository admin.

## Set-up (KJ, once per environment)

1. **Bucket**: apply the Cloudflare Terraform for the environment (`ficium-backups-uat`).
2. **Keys**, on your own machine: `age-keygen -o ficium-backup-offline.key` and
   `age-keygen -o ficium-backup-restore-test.key`. Keep the offline key in your password
   manager and on paper, never in GitHub. Each file prints its public key (`age1...`).
3. **R2 tokens** (Cloudflare → R2 → Manage API tokens), both scoped to this bucket only:
   *Object Read & Write* for the nightly job, *Object Read only* for the restore test.
4. **GitHub** (ficium-infra → Settings):
   - Variables: `BACKUP_AGE_RECIPIENTS` = both public keys, space-separated;
     `R2_BACKUP_BUCKET` = `ficium-backups-uat`.
   - Environment `backups`: `R2_BACKUP_ENDPOINT` (`https://<account id>.r2.cloudflarestorage.com`),
     `R2_BACKUP_ACCESS_KEY_ID` / `R2_BACKUP_SECRET_ACCESS_KEY` (read & write token), and one
     connection string per database: `BACKUP_URL_PORTAL`, `BACKUP_URL_APP`,
     `BACKUP_URL_APP_ADMIN`, `BACKUP_URL_PORTAL_ADMIN`, `BACKUP_URL_KEYCLOAK`.
     Supabase: the **session pooler** string (port 5432), because GitHub runners have no IPv6 for
     the direct address. Neon: the direct (non-pooled) string. Use an owner login so the dump
     sees past row-level security.
   - Environment `restore-test`: `R2_BACKUP_ENDPOINT`, `R2_BACKUP_READ_ACCESS_KEY_ID` /
     `R2_BACKUP_READ_SECRET_ACCESS_KEY` (read-only token), and `BACKUP_AGE_IDENTITY` = the
     whole content of `ficium-backup-restore-test.key`.
5. Variable `BACKUPS_ENABLED` = `true`, then Actions → *Database backup* → Run workflow, and once
   it is green, *Database restore test* → Run workflow.

## Restoring for real

```bash
aws s3 cp --endpoint-url "$R2_ENDPOINT" s3://ficium-backups-uat/portal/2026/12/11/portal-<ts>.dump.age .
age -d -i ficium-backup-offline.key portal-<ts>.dump.age | pg_restore --dbname "$TARGET_URL" --no-owner
```

Restore into a new database first, check it, then switch. Never restore over a live database.
