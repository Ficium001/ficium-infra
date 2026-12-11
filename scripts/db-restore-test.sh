#!/usr/bin/env bash
# Restore the newest backup of one database into a scratch Postgres and check it.
# Called monthly by .github/workflows/db-restore-test.yml; runnable by hand the same way.
#
#   NAME=portal SCRATCH_URL=postgres://postgres:postgres@localhost:5432/postgres \
#   AGE_IDENTITY_FILE=key.txt R2_ENDPOINT=... R2_BUCKET=... AWS_ACCESS_KEY_ID=... \
#   AWS_SECRET_ACCESS_KEY=... EXPECT_TABLES="ops.schema_migration iam.member" scripts/db-restore-test.sh
#
# Checks: the checksum matches; the backup is newer than MAX_AGE_HOURS (default 30); every
# table in EXPECT_TABLES exists and has rows; pg_restore errors are only about things a plain
# Postgres does not have (hosted-provider roles and extensions). SOURCE_FILE=<path> restores a
# local .dump.age instead of fetching from R2 (for testing).
set -euo pipefail
: "${NAME:?}" "${SCRATCH_URL:?}" "${AGE_IDENTITY_FILE:?}" "${EXPECT_TABLES:?}"
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
if [ -n "${SOURCE_FILE:-}" ]; then
  cp "$SOURCE_FILE" "$work/in.age"; cp "$SOURCE_FILE.sha256" "$work/in.sha256"; key="$SOURCE_FILE"
  stamp=$(date -u -r "$SOURCE_FILE" +%s)
else
  : "${R2_ENDPOINT:?}" "${R2_BUCKET:?}"
  key=$(aws s3 ls --recursive --endpoint-url "$R2_ENDPOINT" "s3://$R2_BUCKET/$NAME/" \
        | awk '{print $4}' | grep '\.dump\.age$' | sort | tail -1)
  [ -n "$key" ] || { echo "$NAME: no backup found" >&2; exit 1; }
  aws s3 cp --only-show-errors --endpoint-url "$R2_ENDPOINT" "s3://$R2_BUCKET/$key" "$work/in.age"
  aws s3 cp --only-show-errors --endpoint-url "$R2_ENDPOINT" "s3://$R2_BUCKET/$key.sha256" "$work/in.sha256"
  t=$(basename "$key" .dump.age); t=${t##*-}            # 20261211T221700Z
  stamp=$(date -u -d "${t:0:4}-${t:4:2}-${t:6:2}T${t:9:2}:${t:11:2}:${t:13:2}Z" +%s)
fi
[ "$(sha256sum "$work/in.age" | cut -d' ' -f1)" = "$(cat "$work/in.sha256")" ] || { echo "$NAME: checksum mismatch" >&2; exit 1; }
age_h=$(( ($(date -u +%s) - stamp) / 3600 ))
[ "$age_h" -le "${MAX_AGE_HOURS:-30}" ] || { echo "$NAME: newest backup is ${age_h} h old" >&2; exit 1; }
db="restore_${NAME//-/_}_$$"
psql "$SCRATCH_URL" -X -q -v ON_ERROR_STOP=1 -c "CREATE DATABASE $db"
trap 'psql "$SCRATCH_URL" -X -q -c "DROP DATABASE IF EXISTS $db" >/dev/null 2>&1; rm -rf "$work"' EXIT
target=$(python3 -c 'import sys,urllib.parse as u;p=u.urlsplit(sys.argv[1]);print(u.urlunsplit(p._replace(path="/"+sys.argv[2])))' "$SCRATCH_URL" "$db")
# Decrypted bytes stream straight into pg_restore; they never touch disk.
set +e
age -d -i "$AGE_IDENTITY_FILE" "$work/in.age" | pg_restore --dbname="$target" --no-owner --no-privileges 2> "$work/errors.txt"
rc=("${PIPESTATUS[@]}")
set -e
[ "${rc[0]}" = 0 ] || { echo "$NAME: could not decrypt the backup" >&2; exit 1; }
# Errors a plain Postgres is expected to raise for a hosted database's dump; anything else fails.
unexpected=$(grep -E '^pg_restore: error:' "$work/errors.txt" \
  | grep -vE 'role "[^"]+" does not exist|extension "[^"]+" (is not available|does not exist)|could not open extension control file|schema "(extensions|graphql|graphql_public|pgsodium|pgsodium_masks|vault|realtime|supabase_functions|storage|net|cron|pgbouncer|_realtime|auth|neon)" does not exist|event trigger|publication|subscription' || true)
[ -z "$unexpected" ] || { echo "$NAME: unexpected restore errors:"; echo "$unexpected" | head -20; exit 1; }
for t in $EXPECT_TABLES; do
  n=$(psql "$target" -X -tAc "SELECT count(*) FROM $t") || { echo "$NAME: $t missing after restore" >&2; exit 1; }
  [ "$n" -gt 0 ] || { echo "$NAME: $t restored empty" >&2; exit 1; }
  echo "$NAME: $t restored with $n rows"
done
echo "$NAME: restore OK from $key (${age_h} h old)"
