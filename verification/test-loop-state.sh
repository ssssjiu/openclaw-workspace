#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-loop-state.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT
jq -n '{schemaVersion:1,runId:"state-fixture",taskId:"fixture",status:"EXECUTING",currentStep:"worker",attempt:1,maxAttempts:3,retryCount:0,toolActions:0,tokenUsage:0,sameErrorCount:0,lastErrorFingerprint:"",budgets:{maxTotalSeconds:60,maxToolActions:10,maxRetries:2,maxTokens:1000,maxSameError:2},checkpoint:{id:"cp-1",statusAt:"EXECUTING",createdAt:"2026-07-27T00:00:00Z"},evidence:[],startedAt:"2026-07-27T00:00:00Z",updatedAt:"2026-07-27T00:00:01Z"}' > "$tmp/good.json"
bash "$root/verification/validate-loop-state.sh" "$tmp/good.json" >/dev/null || { printf 'LOOP_STATE_TEST_BLOCKED: valid state rejected\n' >&2; exit 2; }
jq '.status="SUCCEEDED" | .verifier={status:"NEEDS_WORK"}' "$tmp/good.json" > "$tmp/bad.json"
if bash "$root/verification/validate-loop-state.sh" "$tmp/bad.json" >/dev/null 2>&1; then printf 'LOOP_STATE_TEST_BLOCKED: invalid verifier state accepted\n' >&2; exit 2; fi
touch "$tmp/STOP"
if bash "$root/verification/validate-loop-state.sh" "$tmp/good.json" "$tmp/STOP" >/dev/null 2>&1; then printf 'LOOP_STATE_TEST_BLOCKED: kill switch ignored\n' >&2; exit 2; fi
printf 'LOOP_STATE_TEST_PASS\n'
