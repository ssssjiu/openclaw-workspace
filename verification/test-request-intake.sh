#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"; tmp="$(mktemp -d /tmp/openclaw-request.XXXXXX)"; trap 'rm -rf "$tmp"' EXIT
jq -n '{requestId:"req-valid",objective:"validate",acceptanceCriteria:[{id:"c1",description:"evidence exists"}],risk:"L2",approvalRequired:true,allowedEffects:[],forbiddenEffects:["deploy"]}' > "$tmp/valid.json"
bash "$root/verification/validate-task-request.sh" "$tmp/valid.json" >/dev/null || exit 1
jq -n '{requestId:"req-invalid",objective:"validate",acceptanceCriteria:[],risk:"L2",approvalRequired:false,allowedEffects:[],forbiddenEffects:[]}' > "$tmp/invalid.json"
if bash "$root/verification/validate-task-request.sh" "$tmp/invalid.json" >/dev/null 2>&1; then printf 'REQUEST_INTAKE_REGRESSION_FAIL\n'; exit 1; fi
printf '%s\n' 'REQUEST_INTAKE_REGRESSION_PASS'
