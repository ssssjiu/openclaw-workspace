#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"; tmp="$(mktemp -d /tmp/openclaw-final-answer.XXXXXX)"; trap 'rm -rf "$tmp"' EXIT
jq -n '{status:"PASS",checks:[{criterion:"c1",result:"pass",evidence:"test evidence"}],requiredFixes:[],summary:"verified"}' > "$tmp/result.json"
jq -n '{claims:[{id:"claim-1",criterionId:"c1",status:"VERIFIED",claim:"check passed",evidence:[{type:"command",location:"test",retrievedAt:"2026-07-26T00:00:00Z"}]}]}' > "$tmp/claims.json"
bash "$root/verification/final-answer-gate.sh" "$tmp/result.json" "$tmp/claims.json" task-1 | jq -e '.status=="VERIFIED"' >/dev/null || exit 1
jq -n '{status:"PASS",checks:[{criterion:"c1",result:"unknown",evidence:"missing"}],requiredFixes:[],summary:"not verified"}' > "$tmp/bad-result.json"
if bash "$root/verification/final-answer-gate.sh" "$tmp/bad-result.json" "$tmp/claims.json" task-1 >/dev/null 2>&1; then printf 'FINAL_ANSWER_REGRESSION_FAIL\n'; exit 1; fi
printf '%s\n' 'FINAL_ANSWER_GATE_REGRESSION_PASS'
