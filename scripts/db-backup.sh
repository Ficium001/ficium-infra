#!/usr/bin/env bash
# Dump one database, encrypt it, upload it to the private R2 backups bucket.
# Plaintext never touches disk: pg_dump | age | upload. Called by .github/workflows/db-backup.yml.
#
#   NAME=portal DB_URL=postgres://... AGE_RECIPIENTS="age1... age1..." \
#   R2_ENDPOINT=https://<account>.r2.cloudflarestorage.com R2_BUCKET=ficium-backups-uat \
#   AWS_ACCESS_KEY_ID=... AWS_SECRET_ACCESS_KEY=... scripts/db-backup.sh
#
# Object: <NAME>/<YYYY>/<MM>/<DD>/<NAME>-<UTC timestamp>.dump.age plus a .sha256 of the
# encrypted bytes. Custom format (-Fc): compressed, restorable table by table.
# DRY_RUN=1 writes to ./backup-out instead of R2 (for testing).
set -euo pipefail
: "${NAME:?}" "${DB_URL:?}" "${AGE_RECIPIENTS:?space-separated age public keys}"
[[ "$NAME" =~ ^[a-z0-9_-]+$ ]] || { echo "bad NAME" >&2; exit 2; }
ts=$(date -u +%Y%m%dT%H%M%SZ); day=$(date -u +%Y/%m/%d)
key="$NAME/$day/$NAME-$ts.dump.age"
rcpt=(); for r in $AGE_RECIPIENTS; do rcpt+=(-r "$r"); done
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
# Encrypted bytes only ever reach disk. pipefail: a failed pg_dump fails the run.
pg_dump --dbname="$DB_URL" --format=custom --compress=6 --no-password --quote-all-identifiers \
  | age "${rcpt[@]}" -o "$work/out.age"
size=$(stat -c %s "$work/out.age")
[ "$size" -gt 1024 ] || { echo "dump of $NAME is only $size bytes: refusing to upload it" >&2; exit 1; }
sha256sum "$work/out.age" | cut -d' ' -f1 > "$work/out.sha256"
if [ "${DRY_RUN:-0}" = 1 ]; then
  mkdir -p "backup-out/$(dirname "$key")"; cp "$work/out.age" "backup-out/$key"; cp "$work/out.sha256" "backup-out/$key.sha256"
else
  : "${R2_ENDPOINT:?}" "${R2_BUCKET:?}"
  aws s3 cp --only-show-errors --endpoint-url "$R2_ENDPOINT" "$work/out.age" "s3://$R2_BUCKET/$key"
  aws s3 cp --only-show-errors --endpoint-url "$R2_ENDPOINT" "$work/out.sha256" "s3://$R2_BUCKET/$key.sha256"
fi
echo "$NAME: $key ($size bytes, encrypted)"
