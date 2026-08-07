#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
checks=()
add() { checks+=("$(jq -cn --arg id "$1" --arg status "$2" --arg evidence "$3" '{id:$id,status:$status,evidence:$evidence}')"); }
exists_all() { local missing=(); for file in "$@"; do [[ -e "$root/$file" ]] || missing+=("$file"); done; ((${#missing[@]}==0)); }
run_readonly() {
  local id="$1"; shift
  local timeout_seconds="${COMPLETION_AUDIT_CHECK_TIMEOUT_SECONDS:-90}"
  if timeout -k 3 "$timeout_seconds" "$@" >/dev/null 2>&1; then
    add "$id" PASS "command passed"
  else
    # A timeout, transport failure, or non-zero verifier result is evidence
    # that the requirement was not evaluated successfully.  It must never be
    # converted into PASS or silently leave the audit hanging.
    add "$id" BLOCKED "command failed or timed out"
  fi
}

exists_all contracts/loop-state.schema.json loops/state.sh verification/validate-loop-state.sh verification/check-loop-budget.sh && add state-budget PASS "state, checkpoint, and budget contracts present" || add state-budget BLOCKED "state/budget implementation missing"
run_readonly worker-verifier bash "$root/verification/run-agent-orchestrator-smoke.sh"
run_readonly negative-regression bash "$root/verification/hallucination-negative-regression.sh"
run_readonly structural bash "$root/verification/run-structural-regression.sh"
run_readonly security bash "$root/verification/run-security-static-regression.sh"
run_readonly readiness bash "$root/verification/check-operational-readiness.sh"
run_readonly privileged-runtime bash "$root/verification/privileged-runtime-preflight.sh"
run_readonly heartbeat bash "$root/verification/run-heartbeat-safety-check.sh"
run_readonly memory bash "$root/verification/test-memory-entry.sh"
run_readonly model-contract bash "$root/verification/test-model-tool-call-benchmark.sh"

receipt="${OPENCLAW_LIVE_APPROVAL_RECEIPT:-/var/lib/openclaw-gateway/live-approval-receipt.json}"
if [[ -f "$receipt" ]] && bash "$root/verification/validate-live-approval-receipt.sh" "$receipt" >/dev/null 2>&1; then
  add approval-positive PASS "Gateway-verified Discord approval receipt validated"
else
  add approval-positive BLOCKED "final live approval receipt is not available or invalid"
fi

audit="$(jq -n --argjson checks "[$(IFS=,; printf '%s' "${checks[*]}")]" \
  '{schemaVersion:1,mode:"completion-audit",automaticMutation:false,externalEffects:[],checks:$checks,status:(if any($checks[]; .status=="BLOCKED") then "INCOMPLETE" else "PASS" end),summary:(if any($checks[]; .status=="BLOCKED") then "Implementation is fail-closed but not fully promoted; review blocked requirements." else "All audited requirements passed." end)}')"
printf '%s\n' "$audit"
[[ "$(jq -r .status <<<"$audit")" == PASS ]] || exit 1
