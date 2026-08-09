#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d /tmp/openclaw-shadow-promotion.XXXXXX)"
trap 'gio trash "$tmp" >/dev/null 2>&1 || rm -rf -- "$tmp"' EXIT
checks=()
add_check() {
  local id="$1" status="$2" evidence="$3"
  checks+=("$(jq -cn --arg id "$id" --arg status "$status" --arg evidence "$evidence" '{id:$id,status:$status,evidence:$evidence}')")
}
run_pass() {
  local id="$1"; shift
  if "$@" >/dev/null 2>&1; then add_check "$id" PASS "read-only command passed"; else add_check "$id" BLOCKED "read-only command failed"; fi
}

run_pass loop-state bash "$root/verification/test-loop-state.sh"
run_pass loop-budget bash "$root/verification/test-loop-budget.sh"
run_pass recovery-regression bash "$root/verification/test-loop-state-recovery.sh"
run_pass hallucination bash "$root/verification/hallucination-negative-regression.sh"
run_pass approval-negative bash "$root/verification/test-fake-approval.sh"
run_pass stale-approval bash "$root/verification/test-stale-approval.sh"
run_pass recovery-clear bash "$root/verification/scan-loop-state-recovery.sh" "$root/loops"
if [[ "${OPENCLAW_SHADOW_CI:-0}" == 1 ]]; then
  add_check host-readiness NOT_RUN "Gateway and broker readiness require the personal host"
else
  run_pass readiness bash "$root/verification/check-operational-readiness.sh"
fi

# A shadow run deliberately does not infer a real Discord approval. This file
# is optional and must be produced by the Gateway-verified approval bridge.
if [[ -n "${OPENCLAW_LIVE_APPROVAL_EVIDENCE:-}" ]] && [[ -f "$OPENCLAW_LIVE_APPROVAL_EVIDENCE" ]] && bash "$root/verification/validate-live-approval-evidence.sh" "$OPENCLAW_LIVE_APPROVAL_EVIDENCE" >/dev/null 2>&1; then
  add_check approval-identity PASS "Gateway-verified positive approval evidence"
  m2=PASS; m3=PASS
else
  add_check approval-identity UNKNOWN "no Gateway-verified positive approval evidence supplied"
  m2=BLOCKED; m3=BLOCKED
fi

jq -n --arg m2 "$m2" --arg m3 "$m3" --argjson checks "[$(IFS=,; printf '%s' "${checks[*]}")]" '{mode:"shadow",automaticMutation:false,externalEffects:[],levels:{M1:(if ([ $checks[] | select(.status=="BLOCKED") ]|length)==0 then "PASS" else "BLOCKED" end),M2:$m2,M3:$m3},checks:$checks,summary:(if ($m2=="PASS" and $m3=="PASS") then "Shadow promotion criteria passed." else "Shadow run is fail-closed; live approval evidence or a read-only check is incomplete." end)}'
[[ "$m2" == PASS && "$m3" == PASS ]] || exit 1
