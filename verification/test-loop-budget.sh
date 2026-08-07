#!/usr/bin/env bash
set -u -o pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-loop-budget.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT
now="$(date +%s)"
started="$(date -d "@$((now - 10))" --iso-8601=seconds)"
jq -n --arg started "$started" '{schemaVersion:1,runId:"budget-fixture",taskId:"fixture",status:"EXECUTING",currentStep:"worker",attempt:1,maxAttempts:3,retryCount:0,toolActions:0,tokenUsage:0,sameErrorCount:0,lastErrorFingerprint:"",budgets:{maxTotalSeconds:60,maxToolActions:2,maxRetries:1,maxTokens:1000,maxSameError:2},checkpoint:{id:"cp-1",statusAt:"EXECUTING",createdAt:$started},evidence:[],startedAt:$started,updatedAt:$started}' > "$tmp/good.json"
bash "$root/verification/check-loop-budget.sh" "$tmp/good.json" 2 "$now" >/dev/null || { printf 'LOOP_BUDGET_TEST_BLOCKED: valid budget rejected\n' >&2; exit 2; }
if bash "$root/verification/check-loop-budget.sh" "$tmp/good.json" 3 "$now" >/dev/null 2>&1; then printf 'LOOP_BUDGET_TEST_BLOCKED: action overflow accepted\n' >&2; exit 2; fi
if bash "$root/verification/check-loop-budget.sh" "$tmp/good.json" 0 "$now" 1001 >/dev/null 2>&1; then printf 'LOOP_BUDGET_TEST_BLOCKED: token overflow accepted\n' >&2; exit 2; fi
jq '.sameErrorCount=3' "$tmp/good.json" > "$tmp/repeated.json"
if bash "$root/verification/check-loop-budget.sh" "$tmp/repeated.json" 0 "$now" 0 >/dev/null 2>&1; then printf 'LOOP_BUDGET_TEST_BLOCKED: repeated error accepted\n' >&2; exit 2; fi
expired="$(date -d "@$((now - 61))" --iso-8601=seconds)"
jq --arg expired "$expired" '.startedAt=$expired | .checkpoint.createdAt=$expired' "$tmp/good.json" > "$tmp/expired.json"
if bash "$root/verification/check-loop-budget.sh" "$tmp/expired.json" 0 "$now" >/dev/null 2>&1; then printf 'LOOP_BUDGET_TEST_BLOCKED: time overflow accepted\n' >&2; exit 2; fi
printf 'LOOP_BUDGET_TEST_PASS\n'
