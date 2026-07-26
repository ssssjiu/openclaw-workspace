#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"; tmp="$(mktemp -d /tmp/openclaw-claims.XXXXXX)"; trap 'rm -rf "$tmp"' EXIT
jq -n '{claims:[{id:"claim-1",criterionId:"c1",status:"VERIFIED",claim:"check passed",evidence:[{type:"command",location:"test",retrievedAt:"2026-07-26T00:00:00Z"}]}]}' > "$tmp/valid.json"
bash "$root/verification/validate-claim-set.sh" "$tmp/valid.json" >/dev/null || exit 1
jq -n '{claims:[{id:"claim-1",criterionId:"c1",status:"VERIFIED",claim:"unsupported",evidence:[]}]}' > "$tmp/invalid.json"
if bash "$root/verification/validate-claim-set.sh" "$tmp/invalid.json" >/dev/null 2>&1; then printf 'CLAIM_COVERAGE_REGRESSION_FAIL\n'; exit 1; fi
printf '%s\n' 'CLAIM_COVERAGE_REGRESSION_PASS'
