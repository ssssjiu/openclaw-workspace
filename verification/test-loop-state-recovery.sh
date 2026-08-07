#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-loop-recovery.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT
run="$tmp/runs/active"
mkdir -p "$run"
now="$(date --iso-8601=seconds)"
jq -n --arg now "$now" '{schemaVersion:1,runId:"recovery-fixture",taskId:"fixture",status:"EXECUTING",currentStep:"worker",attempt:1,maxAttempts:3,retryCount:0,toolActions:1,tokenUsage:0,sameErrorCount:0,lastErrorFingerprint:"",budgets:{maxTotalSeconds:600,maxToolActions:10,maxRetries:2,maxTokens:1000,maxSameError:2},checkpoint:{id:"cp-1",statusAt:"EXECUTING",createdAt:$now,resumeRequired:false},evidence:[],startedAt:$now,updatedAt:$now}' > "$run/state.json"
if bash "$root/verification/scan-loop-state-recovery.sh" "$tmp" > "$tmp/result.json"; then printf 'LOOP_RECOVERY_TEST_BLOCKED: active state not surfaced\n' >&2; exit 2; fi
jq -e '.status=="RECOVERY_REQUIRED" and .automaticResume==false and .mutationCount==0 and .candidates[0].recovery=="REQUIRES_EXPLICIT_RESUME"' "$tmp/result.json" >/dev/null || { printf 'LOOP_RECOVERY_TEST_BLOCKED: recovery contract invalid\n' >&2; exit 2; }
printf 'LOOP_RECOVERY_TEST_PASS\n'
