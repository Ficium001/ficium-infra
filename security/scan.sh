#!/usr/bin/env bash
# scan.sh <name> <web|api> <https target> <output dir>
# Runs one ZAP plan. Refuses any target that is not a UAT host: production is never attacked.
set -euo pipefail
name=$1 kind=$2 target=${3%/} out=$4
here=$(cd "$(dirname "$0")" && pwd)

if ! [[ $target =~ ^https://[a-z0-9-]+-uat\.ficium\.net$ ]] && ! { [ "${SCAN_SELFTEST:-}" = 1 ] && [[ $target =~ ^http://127\.0\.0\.1:[0-9]+$ ]]; }; then
  echo "::error::$target is not a UAT host; refusing to scan"; exit 2
fi

hdr=()
if [ "$kind" = web ]; then
  : "${CF_ACCESS_CLIENT_ID:?not set}" "${CF_ACCESS_CLIENT_SECRET:?not set}"
  hdr=(-H "CF-Access-Client-Id: $CF_ACCESS_CLIENT_ID" -H "CF-Access-Client-Secret: $CF_ACCESS_CLIENT_SECRET")
  probe=$target/
else
  probe=$target/v1/openapi.json
fi
# A scan of Cloudflare's login or block page would look clean. Fail instead.
code=$(curl -s -m 30 -o /dev/null -w '%{http_code}' "${hdr[@]}" "$probe" || true)
[ "$code" = 200 ] || { echo "::error::$name: expected the app at $probe, got HTTP $code; not scanned"; exit 3; }

mkdir -p "$out"; out=$(cd "$out" && pwd)
export SCAN_TARGET=$target SCAN_NAME=$name SCAN_OUT=$out
# ZAP's own output can name findings, so it goes to a file that is never uploaded.
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
python3 -c 'import os, re, sys; print(re.sub(r"@([A-Z_]+)@", lambda m: os.environ[m[1]], sys.stdin.read()))' \
  < "$here/zap/$kind.yaml" > "$work/plan.yaml"
rc=0
"$ZAP_HOME/zap.sh" -cmd -silent -dir "$work/home" -autorun "$work/plan.yaml" > "$out/$name.log" 2>&1 || rc=$?
[ "$rc" = 0 ] && [ -s "$out/$name.json" ] || { echo "::error::$name: ZAP did not finish (exit $rc)"; exit 4; }
echo "$name: scanned"
