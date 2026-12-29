#!/usr/bin/env bash
# Open the newest file backup and check every file in it against its checksum.
# Called monthly by .github/workflows/db-restore-test.yml. Decrypted files live only in memory.
#
#   NAME=app-files AGE_IDENTITY_FILE=key.txt R2_ENDPOINT=... R2_BUCKET=... \
#   AWS_ACCESS_KEY_ID=... AWS_SECRET_ACCESS_KEY=... scripts/files-restore-test.sh
set -euo pipefail
: "${NAME:?}" "${AGE_IDENTITY_FILE:?}" "${R2_ENDPOINT:?}" "${R2_BUCKET:?}"
umask 077
work=$(mktemp -d); ram=$(mktemp -d -p /dev/shm); trap 'rm -rf "$work" "$ram"' EXIT
r2() { aws --endpoint-url "$R2_ENDPOINT" s3 "$@"; }
key=$(r2 ls --recursive "s3://$R2_BUCKET/$NAME/" | awk '{print $4}' | grep '\.tar\.age$' | sort | tail -1) || true
[ -n "$key" ] || { echo "$NAME: no backup found" >&2; exit 1; }
r2 cp --only-show-errors "s3://$R2_BUCKET/$key" "$work/in.age"
r2 cp --only-show-errors "s3://$R2_BUCKET/$key.sha256" "$work/in.sha256"
[ "$(sha256sum "$work/in.age" | cut -d' ' -f1)" = "$(cat "$work/in.sha256")" ] || { echo "$NAME: checksum mismatch" >&2; exit 1; }
t=$(basename "$key" .tar.age); t=${t##*-}            # 20261211T221700Z
stamp=$(date -u -d "${t:0:4}-${t:4:2}-${t:6:2}T${t:9:2}:${t:11:2}:${t:13:2}Z" +%s)
age_h=$(( ($(date -u +%s) - stamp) / 3600 ))
[ "$age_h" -le "${MAX_AGE_HOURS:-30}" ] || { echo "$NAME: newest backup is ${age_h} h old" >&2; exit 1; }
age -d -i "$AGE_IDENTITY_FILE" "$work/in.age" | tar -C "$ram" -xf - || { echo "$NAME: could not open the backup" >&2; exit 1; }
n=$(wc -l < "$ram/MANIFEST.sha256")
[ "$n" -gt 0 ] || { echo "$NAME: the backup is empty" >&2; exit 1; }
# Counts only: file names are client data and workflow logs are not private.
(cd "$ram" && sha256sum --check --status MANIFEST.sha256) 2>/dev/null || { echo "$NAME: a file is missing or damaged" >&2; exit 1; }
echo "$NAME: restore OK, $n files match their checksums (${age_h} h old)"
