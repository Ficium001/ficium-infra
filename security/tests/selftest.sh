#!/usr/bin/env bash
# Proves the scanner works before its "clean" is believed: against a weak local app it must
# find a planted hole and send the Access token on every page request.
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
python3 weak_app.py 8099 "$tmp/calls" & app=$!
trap 'kill $app; rm -rf "$tmp"' EXIT
sleep 1
export SCAN_SELFTEST=1 CF_ACCESS_CLIENT_ID=selftest-id CF_ACCESS_CLIENT_SECRET=selftest-secret
../scan.sh web web http://127.0.0.1:8099 "$tmp/out"
grep -q '^/p2 selftest-id$' "$tmp/calls" || { echo "::error::selftest: pages not crawled with the token"; exit 1; }
if grep -v ' selftest-id$' "$tmp/calls"; then echo "::error::selftest: a request went without the token"; exit 1; fi
if grep -rq selftest-secret "$tmp/out"; then echo "::error::selftest: the token is in the output"; exit 1; fi
../scan.sh api api http://127.0.0.1:8099 "$tmp/out"
grep -q 'Cross Site Scripting' "$tmp/out/api.json" || { echo "::error::selftest: planted hole not found"; exit 1; }
echo "selftest passed"
