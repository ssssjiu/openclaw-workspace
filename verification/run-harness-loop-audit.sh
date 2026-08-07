#!/usr/bin/env bash
set -u -o pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
checks=()
add_check() {
  local id="$1" status="$2" evidence="$3"
  checks+=("$(jq -cn --arg id "$id" --arg status "$status" --arg evidence "$evidence" '{id:$id,status:$status,evidence:$evidence}')")
}

if bash "$root/loops/init-harness.sh" >/dev/null 2>&1; then
  add_check handoff PASS "initializer, feature list, progress, and policy files are present"
else
  add_check handoff BLOCKED "harness handoff contract is incomplete"
fi

if [[ -f "$root/contracts/task-request.schema.json" && -f "$root/contracts/worker-evidence.schema.json" && -f "$root/contracts/verification-result.schema.json" ]]; then
  add_check contracts PASS "request, worker evidence, and verifier contracts are present"
else
  add_check contracts BLOCKED "one or more harness contracts are missing"
fi

if rg -q 'fresh.?context|independent|BLOCKED_EVALUATION' "$root/skills/task-orchestrator/SKILL.md" "$root/loops"; then
  add_check verifier PASS "fresh evaluator and blocked-evaluation policy are declared"
else
  add_check verifier BLOCKED "independent verifier policy is missing"
fi

if rg -q 'automaticResume:false|automaticResume=false|automatic resume' "$root/verification/run-heartbeat-safety-check.sh" "$root/loops/HARNESS-STATE.json"; then
  add_check heartbeat PASS "heartbeat/recovery path is report-only"
else
  add_check heartbeat BLOCKED "automatic resume policy is not explicit"
fi

if bash "$root/verification/test-loop-budget.sh" >/dev/null 2>&1 && bash "$root/verification/test-loop-state-recovery.sh" >/dev/null 2>&1; then
  add_check controls PASS "budget and restart recovery tests passed"
else
  add_check controls BLOCKED "budget or restart recovery test failed"
fi

if rg -q 'approval|mutation|rollback' "$root/loops/CONTRACT.md" "$root/verification/mutation-gate.sh"; then
  add_check authority PASS "approval-bound mutation and rollback controls are present"
else
  add_check authority BLOCKED "mutation authority boundary is incomplete"
fi

jq -n --argjson checks "[$(IFS=,; printf '%s' "${checks[*]}")]" '{schemaVersion:1,mode:"harness-loop-audit",automaticMutation:false,externalEffects:[],checks:$checks,status:(if any($checks[]; .status=="BLOCKED") then "BLOCKED_EVALUATION" else "PASS" end),summary:(if any($checks[]; .status=="BLOCKED") then "Harness audit requires review." else "Harness and loop contracts are present; run the full completion audit for runtime proof." end)}'
