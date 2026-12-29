#!/usr/bin/env bash
# Back up the files in one project's Supabase storage buckets (KYC documents, client and bank
# documents): one encrypted archive in the private R2 backups bucket.
# A database dump holds only the list of these files, never the files.
# Plaintext lives only in memory (/dev/shm). Called by .github/workflows/db-backup.yml.
#
#   NAME=app-files SRC_BUCKETS="kyc-documents documents" SRC_REGION=ap-south-1 \
#   SRC_ENDPOINT=https://<ref>.storage.supabase.co/storage/v1/s3 \
#   SRC_ACCESS_KEY_ID=... SRC_SECRET_ACCESS_KEY=... AGE_RECIPIENTS="age1... age1..." \
#   R2_ENDPOINT=... R2_BUCKET=... AWS_ACCESS_KEY_ID=... AWS_SECRET_ACCESS_KEY=... scripts/files-backup.sh
#
# Object: <NAME>/<YYYY>/<MM>/<DD>/<NAME>-<UTC timestamp>.tar.age plus a .sha256 of the encrypted
# bytes. The archive holds files/<bucket>/<path> and MANIFEST.sha256, a checksum of every file.
set -euo pipefail
: "${NAME:?}" "${SRC_BUCKETS:?}" "${SRC_ENDPOINT:?}" "${SRC_REGION:?}" "${SRC_ACCESS_KEY_ID:?}" "${SRC_SECRET_ACCESS_KEY:?}"
: "${AGE_RECIPIENTS:?space-separated age public keys}" "${R2_ENDPOINT:?}" "${R2_BUCKET:?}"
[[ "$NAME" =~ ^[a-z0-9_-]+$ ]] || { echo "bad NAME" >&2; exit 2; }
umask 077
ts=$(date -u +%Y%m%dT%H%M%SZ); day=$(date -u +%Y/%m/%d)
key="$NAME/$day/$NAME-$ts.tar.age"
rcpt=(); for r in $AGE_RECIPIENTS; do rcpt+=(-r "$r"); done
work=$(mktemp -d); ram=$(mktemp -d -p /dev/shm); trap 'rm -rf "$work" "$ram"' EXIT
# Neither Supabase nor R2 is AWS: bucket in the path, and only the checksums they need.
printf '[default]\ns3 =\n    addressing_style = path\n' > "$work/aws.cfg"
export AWS_CONFIG_FILE="$work/aws.cfg" AWS_REQUEST_CHECKSUM_CALCULATION=when_required AWS_RESPONSE_CHECKSUM_VALIDATION=when_required
src() {
  AWS_ACCESS_KEY_ID="$SRC_ACCESS_KEY_ID" AWS_SECRET_ACCESS_KEY="$SRC_SECRET_ACCESS_KEY" \
    AWS_DEFAULT_REGION="$SRC_REGION" AWS_REGION="$SRC_REGION" aws --endpoint-url "$SRC_ENDPOINT" "$@"
}
total=0
for b in $SRC_BUCKETS; do
  src s3api list-objects-v2 --bucket "$b" --output json > "$ram/list.json"
  read -r want bytes < <(python3 -c 'import json,sys
t = sys.stdin.read().strip()
o = [x for x in (json.loads(t) if t else {}).get("Contents") or [] if not x["Key"].endswith("/")]
print(len(o), sum(x["Size"] for x in o))' < "$ram/list.json")
  free=$(df --output=avail -B1 /dev/shm | tail -1)
  [ "$bytes" -lt "$free" ] || { echo "$NAME: $b is $bytes bytes, more than the $free free in memory" >&2; exit 1; }
  mkdir -p "$ram/files/$b"
  src s3 cp --recursive --only-show-errors "s3://$b/" "$ram/files/$b/"
  # Fewer files than listed means an incomplete copy. More is only an upload during the run.
  got=$(find "$ram/files/$b" -type f -printf . | wc -c)
  [ "$got" -ge "$want" ] || { echo "$NAME: $b has $want files but only $got were copied" >&2; exit 1; }
  total=$((total + got))
done
[ "$total" -gt 0 ] || { echo "$NAME: no files in any bucket: refusing to call that a backup" >&2; exit 1; }
(cd "$ram" && find files -type f -print0 | sort -z | xargs -0 sha256sum > MANIFEST.sha256)
tar -C "$ram" -cf - MANIFEST.sha256 files | age "${rcpt[@]}" -o "$work/out.age"
sha256sum "$work/out.age" | cut -d' ' -f1 > "$work/out.sha256"
aws s3 cp --only-show-errors --endpoint-url "$R2_ENDPOINT" "$work/out.age" "s3://$R2_BUCKET/$key"
aws s3 cp --only-show-errors --endpoint-url "$R2_ENDPOINT" "$work/out.sha256" "s3://$R2_BUCKET/$key.sha256"
echo "$NAME: $key ($total files, $(stat -c %s "$work/out.age") bytes, encrypted)"
